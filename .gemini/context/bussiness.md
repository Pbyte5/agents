# Business Context - Café Andino
Café Andino (a fictional company) has three physical stores and one online store. The physical stores send their sales data in CSV format, the online store sends orders in JSON format, and the sales team maintains a customer master list. Management requires:

Data separated into layers, with automated loading and no duplicates.

A daily summary that updates only when new data arrives.

Fast queries over a large historical dataset, with controlled costs.

Access controls so each person sees only what pertains to them, and customer email addresses are not visible to everyone.

A team of agents to help operate and review all of this, without executing any critical actions on their own.

## Operation: Coffee shop chain with 3 physical stores (Bogotá, Medellín, Cali) and an online ordering channel.
## Catalog and Unit Prices (COP):
- Americano coffee: $6,500
- Croissant: $8,000
- Cappuccino: $9,000

## Data Sources:
- Physical stores: Report in CSV (ventas_*.csv).
- Online channel: Reports in    JSON format (pedidos_*.json).
