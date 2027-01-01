use godot::classes::Node3D;
use godot::prelude::*;
use std::collections::{HashMap, HashSet};

const PARK: Color = Color::from_rgba(0.17, 0.44, 0.20, 0.85);
const ROAD: Color = Color::from_rgba(0.76, 0.78, 0.82, 0.95);
const DEAD: Color = Color::from_rgba(0.94, 0.30, 0.26, 0.90);
const WHITE: Color = Color::from_rgba(0.973, 0.980, 0.988, 1.);
fn accent() -> Color {
    Color::from_rgba8(69, 245, 210, 255)
}
struct Junction {
    id: String,
    point: Vector2,
    kind: String,
    height: f32,
    radius: f64,
}
struct Street {
    a: usize,
    b: usize,
    edge: VarDictionary,
    width: f64,
    color: Color,
}
fn string(row: &VarDictionary, key: &str) -> String {
    row.get(key)
        .map(|s| s.to::<GString>().to_string())
        .unwrap_or_default()
}
fn number(row: &VarDictionary, key: &str, fallback: f64) -> f64 {
    row.get(key)
        .and_then(|v| {
            v.try_to::<f64>()
                .ok()
                .or_else(|| v.try_to::<i64>().ok().map(|n| n as f64))
        })
        .unwrap_or(fallback)
}
fn road_color(e: &VarDictionary, marine: bool) -> Color {
    let tier = string(e, "tier");
    if marine {
        return match tier.as_str() {
            "bridge" => Color::from_rgba(0.76, 0.80, 0.86, 0.96),
            "viaduct" => Color::from_rgba(0.24, 0.72, 0.84, 0.96),
            "atal_main" | "atal_flyover" => accent(),
            "service" => Color::from_rgba(0.60, 0.64, 0.70, 0.85),
            _ => ROAD,
        };
    }
    if e.get("dead_end").is_some_and(|v| v.to::<bool>()) {
        return DEAD;
    }
    match tier.as_str() {
        "arterial" => ROAD,
        "market" => Color::from_rgba(0.62, 0.65, 0.70, 0.92),
        _ => Color::from_rgba(0.96, 0.68, 0.22, 0.88),
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
pub(crate) struct StreetMap {
    base: Base<RefCounted>,
    marine: bool,
    source_nodes: VarDictionary,
    source_edges: Array<VarDictionary>,
    source_parks: Array<VarDictionary>,
    source_boards: Array<VarDictionary>,
    uturns: Array<GString>,
    nodes: Vec<Junction>,
    index: HashMap<String, usize>,
    edges: Vec<Street>,
    neighbors: Vec<Vec<usize>>,
    boards: Vec<(Vector2, GString)>,
    parks: Vec<(Vector2, Vector2, GString)>,
}

impl StreetMap {
    fn pos(&self, key: &str) -> Vector2 {
        self.index
            .get(key)
            .map(|i| self.nodes[*i].point)
            .unwrap_or_default()
    }
    fn valid(&self, i: usize) -> bool {
        self.marine || self.nodes[i].kind != "dead_end"
    }
    fn projection(&self, size: Vector2) -> (f64, Vector2) {
        let (x, y, w, h) = if self.marine {
            (-480., -610., 2500., 1890.)
        } else {
            (-485., -290., 945., 575.)
        };
        let s = ((size.x as f64 - 48.) / w).min((size.y as f64 - 48.) / h);
        (
            s,
            Vector2::new(
                ((size.x as f64 - w * s) * 0.5 - x * s) as f32,
                ((size.y as f64 - h * s) * 0.5 - y * s) as f32,
            ),
        )
    }
}
#[godot_api]
impl StreetMap {
    fn district(marine: bool) -> Gd<Self> {
        let mut engine = godot::classes::Engine::singleton();
        let (key, source) = if marine {
            ("_bharat_marine", include_str!("marine.variant"))
        } else {
            ("_bharat_patna", include_str!("patna.variant"))
        };
        if engine.has_meta(key) {
            // A strong reference on Engine would outlive the GDExtension.
            if let Some(id) = InstanceId::try_from_i64(engine.get_meta(key).to()) {
                if let Ok(map) = Gd::<Self>::try_from_instance_id(id) {
                    return map;
                }
            }
        }
        let data = godot::global::str_to_var(source).to::<VarDictionary>();
        let rows = |id: &str| {
            data.get(id)
                .map(|v| {
                    v.to::<VarArray>()
                        .iter_shared()
                        .map(|x| x.to::<VarDictionary>().into_read_only())
                        .collect::<Array<VarDictionary>>()
                        .into_read_only()
                })
                .unwrap_or_default()
        };
        let nodes = data.at("NODES").to::<VarDictionary>();
        for (_, v) in nodes.iter_shared() {
            v.to::<VarDictionary>().into_read_only();
        }
        let mut map = Self::create(
            nodes.into_read_only(),
            rows("EDGES"),
            rows("LANDMARK_BOARDS"),
            rows("PARKS"),
            marine,
        );
        if marine {
            map.bind_mut().uturns = data
                .at("UTURN_NODES")
                .to::<VarArray>()
                .iter_shared()
                .map(|v| v.to())
                .collect::<Array<GString>>()
                .into_read_only();
        }
        engine.set_meta(key, &map.instance_id().to_i64().to_variant());
        map
    }
    #[func]
    pub(crate) fn marine() -> Gd<Self> {
        Self::district(true)
    }
    #[func]
    pub(crate) fn patna() -> Gd<Self> {
        Self::district(false)
    }
    #[func]
    pub(crate) fn nodes_data(&self) -> VarDictionary {
        self.source_nodes.clone()
    }
    #[func]
    pub(crate) fn edges_data(&self) -> Array<VarDictionary> {
        self.source_edges.clone()
    }
    #[func]
    fn parks_data(&self) -> Array<VarDictionary> {
        self.source_parks.clone()
    }
    #[func]
    fn landmark_boards_data(&self) -> Array<VarDictionary> {
        self.source_boards.clone()
    }
    #[func]
    fn uturn_nodes_data(&self) -> Array<GString> {
        self.uturns.clone()
    }
    #[func]
    pub(crate) fn position_3d(&self, id: GString) -> Vector3 {
        let p = self.point(id.clone());
        Vector3::new(p.x, self.height(id), p.y)
    }
    #[func]
    pub(crate) fn default_spawn(&self, origin: Vector3) -> Transform3D {
        let (from, to) = if self.marine {
            ("digha_se_entry", "kurji_park")
        } else {
            ("daldali_park", "daldali_kabiraj")
        };
        self.spawn(origin, from.into(), to.into())
    }
    #[func]
    fn create(
        nodes: VarDictionary,
        edges: Array<VarDictionary>,
        boards: Array<VarDictionary>,
        parks: Array<VarDictionary>,
        marine: bool,
    ) -> Gd<Self> {
        let mut map = Self::new_gd();
        {
            let mut m = map.bind_mut();
            m.marine = marine;
            m.source_nodes = nodes.clone();
            m.source_edges = edges.clone();
            m.source_parks = parks.clone();
            m.source_boards = boards.clone();
            for (id, row) in nodes.iter_shared() {
                let id = id.to::<GString>().to_string();
                let data = row.to::<VarDictionary>();
                let index = m.nodes.len();
                m.index.insert(id.clone(), index);
                m.neighbors.push(Vec::new());
                m.nodes.push(Junction {
                    id,
                    point: data.at("pos").to(),
                    kind: string(&data, "kind"),
                    height: number(&data, "y", 0.) as f32,
                    radius: number(&data, "radius", 22.),
                });
            }
            for edge in edges.iter_shared() {
                let (Some(&a), Some(&b)) = (
                    m.index.get(&string(&edge, "from")),
                    m.index.get(&string(&edge, "to")),
                ) else {
                    continue;
                };
                m.neighbors[a].push(b);
                m.neighbors[b].push(a);
                m.edges.push(Street {
                    a,
                    b,
                    width: number(&edge, "width", 0.),
                    color: road_color(&edge, marine),
                    edge,
                });
            }
            for row in boards.iter_shared() {
                let point = m.pos(&string(&row, "node"));
                m.boards.push((point, row.at("title").to()));
            }
            for row in parks.iter_shared() {
                m.parks.push((
                    row.at("center").to(),
                    row.at("size").to(),
                    row.at("name").to(),
                ));
            }
        }
        map
    }
    #[func]
    pub(crate) fn point(&self, id: GString) -> Vector2 {
        self.pos(&id.to_string())
    }
    #[func]
    fn height(&self, id: GString) -> f32 {
        self.index
            .get(&id.to_string())
            .map(|i| self.nodes[*i].height)
            .unwrap_or_default()
    }
    #[func]
    fn adjacency(&self) -> VarDictionary {
        let mut result = VarDictionary::new();
        for (i, node) in self.nodes.iter().enumerate() {
            let mut neighbors = VarArray::new();
            for &j in &self.neighbors[i] {
                neighbors.push(&self.nodes[j].id.as_str().to_variant());
            }
            result.set(node.id.as_str(), &neighbors);
        }
        result
    }
    #[func]
    fn edge_between(&self, from: GString, to: GString) -> VarDictionary {
        let (Some(&a), Some(&b)) = (
            self.index.get(&from.to_string()),
            self.index.get(&to.to_string()),
        ) else {
            return VarDictionary::new();
        };
        self.edges
            .iter()
            .find(|e| (a == e.a && b == e.b) || (b == e.a && a == e.b))
            .map(|e| e.edge.clone())
            .unwrap_or_default()
    }
    #[func]
    fn core(&self) -> Array<GString> {
        let mut out = Array::new();
        for (i, n) in self.nodes.iter().enumerate() {
            if self.valid(i) {
                out.push(&GString::from(n.id.as_str()));
            }
        }
        out
    }
    #[func]
    fn connected(&self) -> bool {
        let Some(&start) = self.index.get(if self.marine {
            "digha_rotary"
        } else {
            "daldali_janak"
        }) else {
            return false;
        };
        let mut seen = HashSet::new();
        let mut stack = vec![start];
        while let Some(i) = stack.pop() {
            if seen.insert(i) {
                stack.extend(self.neighbors[i].iter().copied().filter(|j| self.valid(*j)));
            }
        }
        (0..self.nodes.len()).all(|i| !self.valid(i) || seen.contains(&i))
    }
    #[func]
    fn nearest(&self, query: Vector2) -> GString {
        self.nodes
            .iter()
            .min_by(|a, b| {
                a.point
                    .distance_squared_to(query)
                    .total_cmp(&b.point.distance_squared_to(query))
            })
            .map(|n| GString::from(n.id.as_str()))
            .unwrap_or_default()
    }
    #[func]
    fn street(&self, query: Vector2) -> VarDictionary {
        let mut best = 1e20_f64;
        let mut selected = VarDictionary::new();
        let mut closest = query;
        for e in &self.edges {
            let p = self.nodes[e.a].point;
            let d = self.nodes[e.b].point - p;
            let t =
                ((query - p).dot(d) as f64 / (d.length_squared() as f64).max(0.001)).clamp(0., 1.);
            let point = p + d * (t as f32);
            let sq = query.distance_squared_to(point) as f64;
            if sq < best {
                best = sq;
                selected = e.edge.clone();
                closest = point;
            }
        }
        let mut out = VarDictionary::new();
        out.set("edge", &selected);
        out.set("distance", best.sqrt());
        out.set("closest", closest);
        let name = selected.get("name").unwrap_or_else(|| {
            if self.marine {
                "JP Ganga Path".to_variant()
            } else {
                "Patna Gali".to_variant()
            }
        });
        out.set("street_name", &name);
        out
    }
    #[func]
    fn spawn(&self, origin: Vector3, from: GString, to: GString) -> Transform3D {
        let a = self.pos(&from.to_string());
        let b = self.pos(&to.to_string());
        let d = (b - a).try_normalized().unwrap_or(Vector2::UP);
        let p = if self.marine {
            a.lerp(b, 0.25) + Vector2::new(-d.y, d.x) * 5.2
        } else {
            a.lerp(b, 0.35)
        };
        Transform3D::new(
            Basis::looking_at(Vector3::new(d.x, 0., d.y)),
            origin + Vector3::new(p.x, 0.35, p.y),
        )
    }
    #[func]
    fn full_transform(&self, size: Vector2) -> VarDictionary {
        let (s, off) = self.projection(size);
        let mut result = VarDictionary::new();
        result.set("scale", s);
        result.set("offset", off);
        result
    }
    #[func]
    fn paint(
        &self,
        canvas: Gd<Node>,
        bike: Option<Gd<Node3D>>,
        origin: Vector3,
        full: bool,
        bold: Variant,
        semi: Variant,
    ) {
        let size = canvas.get("size").to::<Vector2>();
        let min = if full { 40. } else { 10. };
        if size.x < min || size.y < min {
            return;
        }
        let mut g = Canvas(canvas);
        g.rect(
            Vector2::ZERO,
            size,
            if full {
                Color::from_rgb(0.06, 0.07, 0.09)
            } else {
                Color::from_rgba(0.08, 0.09, 0.11, 0.92)
            },
        );
        if !full && bike.is_none() {
            return;
        }
        let center = size * 0.5;
        let pos = bike
            .as_ref()
            .map(|b| b.get_global_position() - origin)
            .unwrap_or_default();
        let rel = Vector2::new(pos.x, pos.z);
        let (scale, offset) = if full {
            self.projection(size)
        } else {
            (if self.marine { 0.18 } else { 0.55 }, center)
        };
        let project =
            |point: Vector2| offset + (if full { point } else { point - rel }) * (scale as f32);
        if self.marine {
            let river = if full {
                offset.y + 80. * scale as f32
            } else {
                center.y + (-10. - rel.y) * 0.18
            };
            g.rect(
                Vector2::ZERO,
                Vector2::new(size.x, river.clamp(0., size.y)),
                Color::from_rgba(0.08, 0.30, 0.34, if full { 0.72 } else { 0.85 }),
            );
            if full {
                g.label(
                    &bold,
                    Vector2::new(size.x * 0.52, (river - 18.).max(24.)),
                    &"GANGA RIVER".into(),
                    160,
                    14,
                    Color::from_rgb(0.76, 0.92, 0.94),
                );
            }
        } else {
            for (c, sz, title) in &self.parks {
                let p = project(*c);
                let s = *sz * (scale as f32);
                g.rect(p - s * 0.5, s, PARK);
                if full {
                    g.label(
                        &semi,
                        p + Vector2::new(-64., 4.),
                        title,
                        128,
                        12,
                        Color::from_rgb(0.90, 0.98, 0.90),
                    );
                }
            }
        }
        let (factor, low, high) = match (self.marine, full) {
            (true, true) => (0.32, 2.2, 7.5),
            (true, false) => (0.18, 1.8, 4.2),
            (false, true) => (0.65, 2.2, 8.5),
            _ => (0.42, 1.8, 5.2),
        };
        for edge in &self.edges {
            let a = project(self.nodes[edge.a].point);
            let b = project(self.nodes[edge.b].point);
            g.0.call(
                "draw_line",
                &[
                    a.to_variant(),
                    b.to_variant(),
                    edge.color.to_variant(),
                    (edge.width * factor).clamp(low, high).to_variant(),
                ],
            );
        }
        if full {
            for n in &self.nodes {
                let p = project(n.point);
                match n.kind.as_str() {
                    "roundabout" | "loop" if self.marine => {
                        g.circle(p, 6., PARK);
                        g.arc(p, n.radius * scale + 3., 24, 2.5);
                    }
                    "uturn" if self.marine => g.circle(p, 4.5, accent()),
                    "dead_end" if !self.marine => g.circle(p, 4.5, DEAD),
                    "roundabout" => g.arc(p, n.radius * scale, 24, 4.),
                    _ => {}
                }
            }
            for (p, title) in &self.boards {
                let p = project(*p);
                if self.marine {
                    g.label(&bold, p + Vector2::new(-72., -10.), title, 144, 12, WHITE);
                } else {
                    g.circle(p, 5., accent());
                    g.label(&bold, p + Vector2::new(-56., -9.), title, 112, 13, WHITE);
                }
            }
        } else if self.marine {
            let p = project(self.pos("digha_rotary"));
            g.circle(p, 5.5, PARK);
            g.arc(p, 7., 16, 1.8);
        } else {
            g.arc(project(self.pos("jp_golambar")), 12., 16, 2.2);
        }
        if let Some(b) = bike {
            let p = project(rel);
            let f = -b.get_global_transform().basis.col_c();
            let dir = Vector2::new(f.x, f.z)
                .try_normalized()
                .unwrap_or(Vector2::RIGHT);
            let right = Vector2::new(-dir.y, dir.x);
            let (front, back, side) = if full { (12., 8., 7.5) } else { (7., 5., 4.5) };
            let tri = PackedVector2Array::from(&[
                p + dir * front,
                p - dir * back + right * side,
                p - dir * back - right * side,
            ]);
            g.0.call(
                "draw_colored_polygon",
                &[tri.to_variant(), WHITE.to_variant()],
            );
            g.circle(p, if full { 3. } else { 2. }, accent());
        }
    }
}
struct Canvas(Gd<Node>);
impl Canvas {
    fn rect(&mut self, p: Vector2, s: Vector2, color: Color) {
        self.0.call(
            "draw_rect",
            &[
                Rect2::new(p, s).to_variant(),
                color.to_variant(),
                true.to_variant(),
            ],
        );
    }
    fn circle(&mut self, p: Vector2, r: f64, c: Color) {
        self.0.call(
            "draw_circle",
            &[p.to_variant(), r.to_variant(), c.to_variant()],
        );
    }
    fn arc(&mut self, p: Vector2, r: f64, count: i32, width: f64) {
        self.0.call(
            "draw_arc",
            &[
                p.to_variant(),
                r.to_variant(),
                0.0.to_variant(),
                std::f64::consts::TAU.to_variant(),
                count.to_variant(),
                ROAD.to_variant(),
                width.to_variant(),
            ],
        );
    }
    fn label(&mut self, font: &Variant, p: Vector2, text: &GString, w: i32, h: i32, c: Color) {
        self.0.call(
            "draw_string",
            &[
                font.clone(),
                p.to_variant(),
                text.to_variant(),
                1.to_variant(),
                w.to_variant(),
                h.to_variant(),
                c.to_variant(),
            ],
        );
    }
}

// The full-screen overlay lives under the HUD so map zoom is independent of
// the layout editor's mini-map scale. Packed scene connections survive reparenting.
struct MapControls {
    panel: Gd<Node>,
    mini: Gd<Node>,
    street: Gd<Node>,
    overlay: Gd<Node>,
    full: Gd<Node>,
    title: Gd<Node>,
    bold: Variant,
    semi: Variant,
}
#[derive(GodotClass)]
#[class(base=Node,init)]
struct RideNavigator {
    base: Base<Node>,
    #[var]
    bike_body: Option<Gd<Node3D>>,
    #[var]
    map_active: bool,
    #[var]
    allow_warp: bool,
    #[var]
    map_mode: GString,
    #[var]
    map_origin: Vector3,
    streets: Option<Gd<StreetMap>>,
    controls: Option<MapControls>,
    last: GString,
}
#[godot_api]
impl INode for RideNavigator {
    fn ready(&mut self) {
        let panel = self.base().get_parent().unwrap();
        let overlay = self.base().get_node_as::<Node>("FullPatnaMapOverlay");
        let column = overlay.get_node_as::<Node>("Frame/Column");
        let title = column.get_node_as::<Node>("Header/Title");
        let legend = column.get_node_as::<Node>("Header/Legend");
        let mini = panel.get_node_as::<Node>("Column/Canvas");
        let street = panel.get_node_as::<Node>("Column/Street");
        let full = column.get_node_as::<Node>("Canvas");
        let bold = title.get("theme_override_fonts/font");
        let semi = legend.get("theme_override_fonts/font");
        self.controls = Some(MapControls {
            panel,
            mini,
            street,
            overlay,
            full,
            title,
            bold,
            semi,
        });
        self.base_mut().call_deferred("attach_overlay", &[]);
    }
    fn process(&mut self, _delta: f64) {
        if !self.map_active {
            return;
        }
        let (Some(b), Some(map), Some(c)) = (&self.bike_body, &self.streets, &mut self.controls)
        else {
            return;
        };
        if !b.is_instance_valid() {
            return;
        }
        let p = b.get_global_position() - self.map_origin;
        let row = map.bind().street(Vector2::new(p.x, p.z));
        let name = row
            .get("street_name")
            .map(|v| v.stringify())
            .unwrap_or_else(|| {
                if self.map_mode == "marine_drive" {
                    "Marine Drive".into()
                } else {
                    "Daldali Rd".into()
                }
            });
        if self.last != name {
            c.street.set("text", &name.to_variant());
            self.last = name;
        }
        c.mini.call("queue_redraw", &[]);
        if c.overlay.get("visible").to::<bool>() {
            c.full.call("queue_redraw", &[]);
        }
    }
}
#[godot_api]
impl RideNavigator {
    #[signal]
    fn landmark_warp_requested(id: GString, position: Vector3);
    #[func]
    fn attach_overlay(&mut self) {
        if let Some(c) = &mut self.controls {
            if let Some(root) = c.panel.get_parent() {
                c.overlay
                    .call("reparent", &[root.to_variant(), false.to_variant()]);
            }
        }
    }
    #[func]
    fn set_map_context(
        &mut self,
        origin: Vector3,
        active: bool,
        warp: bool,
        mode: GString,
        map: Gd<StreetMap>,
    ) {
        self.map_origin = origin;
        self.map_active = active;
        self.allow_warp = warp;
        self.map_mode = mode;
        self.streets = Some(map);
        if let Some(c) = &mut self.controls {
            c.panel.set("visible", &active.to_variant());
            let title = if self.map_mode == "marine_drive" {
                "MARINE DRIVE · JP SETU · ATAL PATH"
            } else {
                "PATNA KADAMKUAN / DALDALI ROAD MAP"
            };
            c.title.set("text", &title.to_variant());
            if !active {
                c.overlay.set("visible", &false.to_variant());
            }
        }
    }
    #[func]
    fn expand_map(&mut self) {
        if let Some(c) = &mut self.controls {
            c.overlay.set("visible", &true.to_variant());
            c.full.call("queue_redraw", &[]);
        }
    }
    #[func]
    fn close_map(&mut self) {
        if let Some(c) = &mut self.controls {
            c.overlay.set("visible", &false.to_variant());
        }
    }
    fn paint_map(&self, full: bool) {
        if let (Some(c), Some(map)) = (&self.controls, &self.streets) {
            let canvas = if full { &c.full } else { &c.mini };
            map.bind().paint(
                canvas.clone(),
                self.bike_body.as_ref().filter(|b| b.is_instance_valid()).cloned(),
                self.map_origin,
                full,
                c.bold.clone(),
                c.semi.clone(),
            );
        }
    }
    #[func]
    fn draw_mini(&self) {
        self.paint_map(false);
    }
    #[func]
    fn draw_full(&self) {
        self.paint_map(true);
    }
    #[func]
    fn map_input(&mut self, event: Gd<godot::classes::InputEvent>) {
        if !self.allow_warp
            || !event.is_class("InputEventMouseButton")
            || !event.is_pressed()
            || event.get("button_index").to::<i32>() != 1
        {
            return;
        }
        let (Some(c), Some(map)) = (&self.controls, &self.streets) else {
            return;
        };
        let (id, position) = {
            let m = map.bind();
            let (scale, offset) = m.projection(c.full.get("size").to());
            let point = (event.get("position").to::<Vector2>() - offset) / scale.max(0.001) as f32;
            let id = m.nearest(point);
            let p = m.point(id.clone());
            let y = if self.map_mode == "marine_drive" {
                m.height(id.clone())
            } else {
                0.
            };
            (id, self.map_origin + Vector3::new(p.x, y + 0.35, p.y))
        };
        self.base_mut().emit_signal(
            "landmark_warp_requested",
            &[id.to_variant(), position.to_variant()],
        );
        self.close_map();
    }
}
