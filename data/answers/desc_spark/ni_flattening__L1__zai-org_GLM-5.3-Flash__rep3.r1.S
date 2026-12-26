# ni_flattening - flattening coefficient computation
# void ni_flattening(long n, const double *q, double *flat)
# GNU assembler, AT&T syntax, x86-64 System V

    .section .rodata
    .align 16
.LCabs:
    .quad 0x7fffffffffffffff        # sign mask for low double
    .quad 0xffffffffffffffff        # sign mask for high double
.LCeps:
    .double 1e-99
.LC085:
    .double 0.85
.LC01:
    .double 0.10
.LC075:
    .double 0.75
.LCone:
    .double 1.0
.LCzero:
    .double 0.0
.LCtwo:
    .double 2.0

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    # Point %rsi at p[0] = &q[7*(0+2)+4] = q + 7*2*8 + 4*8 = q + 144
    addq   $144, %rsi
    movq   %rdi, %rcx               # loop counter = n

.Lloop:
    # ---- d1 = |p[i+1] - p[i-1]| ----
    # p[i-1] = -56(%rsi), p[i+1] = 56(%rsi) (one cell = 56 bytes)
    movsd  -56(%rsi), %xmm0
    subsd  56(%rsi), %xmm0
    movapd %xmm0, %xmm1
    andpd  .LCabs(%rip), %xmm1      # %xmm1 = d1
    movapd %xmm1, %xmm3             # copy of d1 for the z computation

    # ---- d2 = |p[i+2] - p[i-2]| ----
    movsd  -112(%rsi), %xmm0
    subsd  112(%rsi), %xmm0
    andpd  .LCabs(%rip), %xmm0      # %xmm0 = d2

    # ---- b = d1 / max(d2, 1e-99) ----
    maxsd  .LCeps(%rip), %xmm0
    divsd  %xmm0, %xmm1             # %xmm1 = b

    # ---- z = d1 / (gamma[i] * p[i]) ----
    movsd  8(%rsi), %xmm2           # gamma[i]
    mulsd  (%rsi), %xmm2            # gamma[i] * p[i]
    divsd  %xmm2, %xmm3             # %xmm3 = z

    # ---- a = max(0, min(1, (0.85 - b)/0.10)) ----
    movsd  .LC085(%rip), %xmm4
    subsd  %xmm1, %xmm4
    divsd  .LC01(%rip), %xmm4
    minsd  .LCone(%rip), %xmm4
    maxsd  .LCzero(%rip), %xmm4     # %xmm4 = a

    # ---- branch: if u[i+1] < u[i] ----
    # u[i]   = -24(%rsi) (p[i] - 3 doubles)
    # u[i+1] = 32(%rsi)  (p[i+1] - 3 doubles)
    movsd  -24(%rsi), %xmm0
    comisd 32(%rsi), %xmm0          # compare u[i] vs u[i+1]
    movsd  .LCone(%rip), %xmm0      # default f = 1 (does not affect flags)
    ja     .Lflat                   # u[i] > u[i+1]  <=>  u[i+1] < u[i]

    jmp    .Lstore
.Lflat:
    # f = max(a, min(1, (0.75 - z)/0.50))
    movsd  .LC075(%rip), %xmm0
    subsd  %xmm3, %xmm0
    mulsd  .LCtwo(%rip), %xmm0      # divide by exactly-representable 0.50 == *2
    minsd  .LCone(%rip), %xmm0
    maxsd  %xmm4, %xmm0             # %xmm0 = f

.Lstore:
    # flat[i] = min(1, f)
    minsd  .LCone(%rip), %xmm0
    movsd  %xmm0, (%rdx)
    addq   $56, %rsi                # advance to cell i+1
    addq   $8, %rdx                 # advance flat pointer
    decq   %rcx
    jnz    .Lloop
    ret

    .size ni_flattening, .-ni_flattening
