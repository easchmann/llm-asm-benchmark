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
    # rdi = n, rsi = q, rdx = flat
    # Point rsi at p[0] = &q[7*(0+2)+4] = q + 7*2*8 + 4*8 = q + 144
    lea    rsi, [rsi+144]
    mov    rcx, rdi                # loop counter = n

.Lloop:
    # ---- d1 = |p[i+1] - p[i-1]| ----
    # p[i-1] = [rsi-56], p[i+1] = [rsi+56] (one cell = 56 bytes)
    movsd  xmm0, [rsi-56]
    subsd  xmm0, [rsi+56]
    movapd xmm1, xmm0
    andpd  xmm1, .LCabs(%rip)       # xmm1 = d1
    movapd xmm3, xmm1               # copy of d1 for the z computation

    # ---- d2 = |p[i+2] - p[i-2]| ----
    movsd  xmm0, [rsi-112]
    subsd  xmm0, [rsi+112]
    andpd  xmm0, .LCabs(%rip)       # xmm0 = d2

    # ---- b = d1 / max(d2, 1e-99) ----
    maxsd  xmm0, .LCeps(%rip)
    divsd  xmm1, xmm0               # xmm1 = b

    # ---- z = d1 / (gamma[i] * p[i]) ----
    movsd  xmm2, [rsi+8]            # gamma[i]
    mulsd  xmm2, [rsi]              # gamma[i] * p[i]
    divsd  xmm3, xmm2               # xmm3 = z

    # ---- a = max(0, min(1, (0.85 - b)/0.10)) ----
    movsd  xmm4, .LC085(%rip)
    subsd  xmm4, xmm1
    divsd  xmm4, .LC01(%rip)
    minsd  xmm4, .LCone(%rip)
    maxsd  xmm4, .LCzero(%rip)      # xmm4 = a

    # ---- branch: if u[i+1] < u[i] ----
    # u[i]   = [rsi-24] (p[i] - 3 doubles)
    # u[i+1] = [rsi+32] (p[i+1] - 3 doubles)
    movsd  xmm0, [rsi-24]
    comisd xmm0, [rsi+32]           # compare u[i] vs u[i+1]
    movsd  xmm0, .LCone(%rip)       # default f = 1 (does not affect flags)
    ja     .Lflat                   # u[i] > u[i+1]  <=>  u[i+1] < u[i]

    jmp    .Lstore
.Lflat:
    # f = max(a, min(1, (0.75 - z)/0.50))
    movsd  xmm0, .LC075(%rip)
    subsd  xmm0, xmm3
    mulsd  xmm0, .LCtwo(%rip)       # divide by exactly-representable 0.50 == *2
    minsd  xmm0, .LCone(%rip)
    maxsd  xmm0, xmm4               # xmm0 = f

.Lstore:
    # flat[i] = min(1, f)
    minsd  xmm0, .LCone(%rip)
    movsd  [rdx], xmm0
    add    rsi, 56                 # advance to cell i+1
    add    rdx, 8                  # advance flat pointer
    dec    rcx
    jnz    .Lloop
    ret

    .size ni_flattening, .-ni_flattening
