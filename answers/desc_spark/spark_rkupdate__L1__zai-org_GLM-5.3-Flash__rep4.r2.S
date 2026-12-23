# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Scalar SSE2 double instructions only.

    .text

    .section .rodata
    .align 8
.Lconst_half:
    .double 0.5

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    # Integer arguments:
    #   n     -> %rdi
    #   s0    -> %rsi
    #   s     -> %rdx
    #   flux  -> %rcx
    # Floating point arguments (all in xmm0-xmm6, none on the stack):
    #   dt        -> %xmm0
    #   dx        -> %xmm1
    #   c1        -> %xmm2
    #   c2        -> %xmm3
    #   c3        -> %xmm4
    #   smalldens -> %xmm5
    #   smalle    -> %xmm6   <-- 7th FP arg: xmm6, NOT a stack argument

    # ------------------------------------------------------------------
    # Invariants kept in dedicated registers:
    #   %xmm8  = c1          %xmm9  = c2
    #   %xmm10 = dfac = -(c3 * dt / dx)
    #   %xmm11 = smalldens   %xmm12 = smalle     %xmm13 = 0.5
    # Per-cell (reloaded every iteration):
    #   %xmm14 = rho0        %xmm15 = rho        %xmm2 = rho'
    # Scratch: %xmm0, %xmm1, %xmm3, %xmm4, %xmm7
    # ------------------------------------------------------------------
    movapd  %xmm2, %xmm8            # c1
    movapd  %xmm3, %xmm9            # c2
    movapd  %xmm5, %xmm11           # smalldens
    movapd  %xmm6, %xmm12           # smalle (xmm6!)
    movsd   .Lconst_half(%rip), %xmm13

    # dfac = c3 * (-(dt / dx))
    movapd  %xmm0, %xmm10
    divsd   %xmm1, %xmm10           # dt / dx
    mulsd   %xmm4, %xmm10           # c3 * (dt / dx)
    xorps   %xmm0, %xmm0            # 0.0
    subsd   %xmm10, %xmm0           # -c3 * (dt / dx)
    movapd  %xmm0, %xmm10

    # Loop setup.
    #   %rsi = s0 (current cell)        +48 bytes per iteration
    #   %rdx = s  (current cell)        +48 bytes per iteration
    #   %rcx = flux, left face of cell  +40 bytes per iteration
    #   %r8  = flux+5, right face       +40 bytes per iteration
    #   %r10 = iteration counter
    mov     %rdi, %r10
    leaq    40(%rcx), %r8

    .p2align 4
.Lloop:
    pxor    %xmm7, %xmm7            # sum of squares vx'^2+vy'^2+vz'^2 = 0

    # ---------------- component 0: density ----------------
    movsd   (%rsi), %xmm2           # rho0
    movapd  %xmm2, %xmm14           # save rho0
    mulsd   %xmm8, %xmm2            # c1 * U0[0]
    movsd   (%rdx), %xmm1           # rho (read of s)
    movapd  %xmm1, %xmm15           # save rho
    mulsd   %xmm9, %xmm1            # c2 * Us[0]
    movsd   (%r8), %xmm3            # flux[i+1][0]
    subsd   (%rcx), %xmm3           # flux[i+1][0] - flux[i][0]
    mulsd   %xmm10, %xmm3           # dfac * (difference)
    addsd   %xmm1, %xmm2            # + c2 * Us[0]
    addsd   %xmm3, %xmm2            # + flux term -> W[0]
    maxsd   %xmm11, %xmm2           # rho' = max(W[0], smalldens)
    movsd   %xmm2, (%rdx)           # s[i].rho = rho'

    # ---------------- component 1: x-velocity ----------------
    movsd   8(%rsi), %xmm0          # vx0
    mulsd   %xmm14, %xmm0           # rho0 * vx0
    mulsd   %xmm8, %xmm0            # c1 * U0[1]
    movsd   8(%rdx), %xmm1          # vx
    mulsd   %xmm15, %xmm1           # rho * vx
    mulsd   %xmm9, %xmm1            # c2 * Us[1]
    movsd   8(%r8), %xmm3           # flux[i+1][1]
    subsd   8(%rcx), %xmm3          # difference
    mulsd   %xmm10, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0            # W[1]
    divsd   %xmm2, %xmm0            # vx' = W[1] / rho'
    movsd   %xmm0, 8(%rdx)          # s[i].vx = vx'
    mulsd   %xmm0, %xmm0            # vx'^2
    addsd   %xmm0, %xmm7

    # ---------------- component 2: y-velocity ----------------
    movsd   16(%rsi), %xmm0         # vy0
    mulsd   %xmm14, %xmm0
    mulsd   %xmm8, %xmm0            # c1 * U0[2]
    movsd   16(%rdx), %xmm1         # vy
    mulsd   %xmm15, %xmm1
    mulsd   %xmm9, %xmm1            # c2 * Us[2]
    movsd   16(%r8), %xmm3          # flux[i+1][2]
    subsd   16(%rcx), %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0            # W[2]
    divsd   %xmm2, %xmm0            # vy' = W[2] / rho'
    movsd   %xmm0, 16(%rdx)         # s[i].vy = vy'
    mulsd   %xmm0, %xmm0            # vy'^2
    addsd   %xmm0, %xmm7

    # ---------------- component 3: z-velocity ----------------
    movsd   24(%rsi), %xmm0         # vz0
    mulsd   %xmm14, %xmm0
    mulsd   %xmm8, %xmm0            # c1 * U0[3]
    movsd   24(%rdx), %xmm1         # vz
    mulsd   %xmm15, %xmm1
    mulsd   %xmm9, %xmm1            # c2 * Us[3]
    movsd   24(%r8), %xmm3          # flux[i+1][3]
    subsd   24(%rcx), %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0            # W[3]
    divsd   %xmm2, %xmm0            # vz' = W[3] / rho'
    movsd   %xmm0, 24(%rdx)         # s[i].vz = vz'
    mulsd   %xmm0, %xmm0            # vz'^2
    addsd   %xmm0, %xmm7

    # ---------------- component 4: total energy ----------------
    movsd   32(%rsi), %xmm0         # E0
    mulsd   %xmm14, %xmm0
    mulsd   %xmm8, %xmm0            # c1 * U0[4]
    movsd   32(%rdx), %xmm1         # E
    mulsd   %xmm15, %xmm1
    mulsd   %xmm9, %xmm1            # c2 * Us[4]
    movsd   32(%r8), %xmm3          # flux[i+1][4]
    subsd   32(%rcx), %xmm3
    mulsd   %xmm10, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0            # W[4]
    divsd   %xmm2, %xmm0            # W[4] / rho'
    maxsd   %xmm12, %xmm0           # E' = max(W[4]/rho', smalle)
    movsd   %xmm0, 32(%rdx)         # s[i].E = E'

    # ---------------- internal energy ----------------
    # e' = max(E' - 0.5 * (vx'^2 + vy'^2 + vz'^2), smalle)
    movapd  %xmm7, %xmm4            # sum of squares
    mulsd   %xmm13, %xmm4           # 0.5 * sumsq
    subsd   %xmm4, %xmm0            # E' - 0.5 * sumsq
    maxsd   %xmm12, %xmm0           # e'
    movsd   %xmm0, 40(%rdx)         # s[i].e = e'

    # ---------------- advance to next cell ----------------
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    addq    $40, %r8
    dec     %r10
    jnz     .Lloop

    ret

    .size   spark_rkupdate, .-spark_rkupdate
