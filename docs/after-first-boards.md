# After the first boards

Come back here once the first D1001 units are on your desk. Goal: open both ways to get a Doppio,
**Build it** and **Ready-made**. Written on 1 January 2027: check prices and terms again.

## 1. Test the units

- [ ] Do the checks in [Before plugging one into a computer](hardware.md#before-plugging-one-into-a-computer)
- [ ] [Load the firmware](hardware.md#load-the-firmware)
- [ ] Pass every item in [First tests on a real board](hardware.md#first-tests-on-a-real-board)

| Result | Notes |
| --- | --- |
| Date, and where the boards were made | |
| Units working / units made | |
| Price paid, with shipping and tax | |
| Extra fees or part changes from the maker | |
| Problems found | |

**If something needs a board change, stop here.** Fix it, give the board the next model number and test again.

## 2. Open "Build it" on PCBWay

People order from a shared project page, and PCBWay makes and ships the boards.

- [ ] Check that PCBWay's sharing terms allow the PolyForm Noncommercial license
- [ ] Upload `gerbers.zip`, `bom.csv` and `cpl.csv` from [`hardware/order/`](../hardware/order/)
- [ ] Have PCBWay confirm the rotation of U1, U2, U3, J1 and J2: `cpl.csv` follows JLCPCB's convention
- [ ] Note the smallest order and its full price, with assembly
- [ ] Order once through the page yourself and test those boards too
- [ ] Say on the page: noncommercial use, the license, the disclaimer, and that the buyer loads the firmware

PCBWay says the designer gets [10% of the board and assembly fees](https://www.pcbway.com/blog/help_center/Details_of_Shared_Project_Earnings_4f78854f.html).

## 3. Open "Ready-made"

One finished unit, firmware loaded, ready to use. The seller is not chosen yet. First candidate:
[Elecrow Partner Seller](https://www.elecrow.com/blog/elecrows-partner-seller-program-sell-your-products-online.html),
which says it stores and ships for a 5% commission.

Before selling any:

- [ ] Get a USB product ID: the current ones are for tests only. See [USB IDs](hardware.md#usb-vendor-and-product-ids)
- [ ] EU: CE assessment (radio, EMC, RoHS). See [Selling boards](hardware.md#selling-boards)
- [ ] US and other countries: check the radio rules, such as FCC, before shipping there
- [ ] Check what else a seller must handle: tax, electronic waste, warranty and returns
- [ ] Decide who loads the firmware and tests each unit
- [ ] Decide if it needs a case and packaging
- [ ] Set the price: unit, testing, certification, shipping, commission and returns
- [ ] Choose the seller, and start with a small batch

## 4. Update the project

Change these only when each option is really open:

- [ ] `README.md`: status table, "Get a Doppio" and the links
- [ ] `site/gen.py`: top note, hardware section, picture caption, "Where it stands", first question and
      the `llms.txt` status. Then run it and publish
- [ ] `hardware/order/SKILL.md` and `mcp/SKILL.md`: status and links
- [ ] `docs/hardware.md`: "Not yet manufactured or tested"
- [ ] `CHANGELOG.md`
- [ ] App stores, which also wait for tested hardware: [stores.md](stores.md)

With an AI agent, say: "The first boards are tested, continue with docs/after-first-boards.md."
