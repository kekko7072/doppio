//! The PAIR button: a short press opens pairing, a 5 second hold erases everything.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Press {
    Short,
    Long,
}

const DEBOUNCE_US: i64 = 30_000;
const LONG_US: i64 = 5_000_000;

#[derive(Default)]
pub struct Button {
    since: Option<i64>,
    done: bool,
}

impl Button {
    pub fn poll(&mut self, down: bool, now_us: i64) -> Option<Press> {
        let held = self.since.map(|t| now_us - t);
        match (down, held) {
            (true, None) => self.since = Some(now_us),
            (true, Some(t)) if t >= LONG_US && !self.done => {
                self.done = true;
                return Some(Press::Long);
            }
            (false, Some(t)) => {
                let short = !self.done && t >= DEBOUNCE_US;
                *self = Self::default();
                return short.then_some(Press::Short);
            }
            _ => {}
        }
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn presses(down_us: i64) -> Vec<Press> {
        let mut b = Button::default();
        (0..down_us + 5000).step_by(1000).filter_map(|t| b.poll(t < down_us, t)).collect()
    }

    #[test]
    fn short_long_and_bounce() {
        assert_eq!(presses(10_000), []);
        assert_eq!(presses(200_000), [Press::Short]);
        assert_eq!(presses(4_900_000), [Press::Short]);
        assert_eq!(presses(9_000_000), [Press::Long]); // once, and not a short press as well
    }
}
