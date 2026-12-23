/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV AMD64 argument registers on entry:
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Only caller-saved registers are used, so no stack frame is needed.
 * Scalar SSE2 only; no calls are made.
 */

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    # k = c3 * dt / dx   (kept in xmm0 for the whole loop)
    mulsd   %xmm4, %xmm0            # xmm0 = dt * c3
    divsd   %xmm1, %xmm0            # xmm0 = (dt * c3) / dx

    # xmm7 = 0.5
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm7

.Lloop:
    # ---------------------------------------------------------------
    # Mass (component 0): N0 = c1*s0[0] + c2*s[0] - k*(F[i+1][0]-F[i][0])
    # then rho = max(N0, smalldens)
    # ---------------------------------------------------------------
    movsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13           # c1 * rho0
    movsd   (%rdx), %xmm14
    mulsd   %xmm3, %xmm14           # c2 * rho
    addsd   %xmm14, %xmm13
    movsd   40(%rcx), %xmm15
    subsd   (%rcx), %xmm15          # F[i+1][0] - F[i][0]
    mulsd   %xmm0, %xmm15           # k * diff
    subsd   %xmm15, %xmm13          # N0
    maxsd   %xmm5, %xmm13           # rho_new = max(N0, smalldens)
    movapd  %xmm13, %xmm8           # xmm8 = rho_new

    # ---------------------------------------------------------------
    # Momentum/energy components v = 1..4
    #   U_v(a) = a[0] * a[v]
    #   N_v    = c1*U_v(s0) + c2*U_v(s) - k*(F[i+1][v]-F[i][v])
    # Results: xmm9 (mx), xmm10 (my), xmm11 (mz), xmm12 (E)
    # ---------------------------------------------------------------

    # v = 1 (x-momentum)
    movsd   8(%rsi), %xmm13
    mulsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   8(%rdx), %xmm14
    mulsd   (%rdx), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   48(%rcx), %xmm15
    subsd   8(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm9

    # v = 2 (y-momentum)
    movsd   16(%rsi), %xmm13
    mulsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   16(%rdx), %xmm14
    mulsd   (%rdx), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   56(%rcx), %xmm15
    subsd   16(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm10

    # v = 3 (z-momentum)
    movsd   24(%rsi), %xmm13
    mulsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   24(%rdx), %xmm14
    mulsd   (%rdx), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   64(%rcx), %xmm15
    subsd   24(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm11

    # v = 4 (total energy per mass times density)
    movsd   32(%rsi), %xmm13
    mulsd   (%rsi), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   32(%rdx), %xmm14
    mulsd   (%rdx), %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movsd   72(%rcx), %xmm15
    subsd   32(%rcx), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm12

    # ---------------------------------------------------------------
    # Velocities: vx, vy, vz = momentum / rho  -> xmm13, xmm14, xmm15
    # ---------------------------------------------------------------
    movapd  %xmm9, %xmm13
    divsd   %xmm8, %xmm13           # vx
    movapd  %xmm10, %xmm14
    divsd   %xmm8, %xmm14           # vy
    movapd  %xmm11, %xmm15
    divsd   %xmm8, %xmm15           # vz

    # Total energy per mass: E = max(N4 / rho, smalle)  -> xmm12
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12

    # Kinetic term: ke = 0.5 * (vx^2 + vy^2 + vz^2)  -> xmm1
    movapd  %xmm13, %xmm1
    mulsd   %xmm1, %xmm1            # vx^2
    movapd  %xmm14, %xmm4
    mulsd   %xmm4, %xmm4            # vy^2
    addsd   %xmm4, %xmm1
    movapd  %xmm15, %xmm4
    mulsd   %xmm4, %xmm4            # vz^2
    addsd   %xmm4, %xmm1
    mulsd   %xmm7, %xmm1            # 0.5 * sum

    # Internal energy per mass: e = max(E - ke, smalle)  -> xmm4
    movapd  %xmm12, %xmm4
    subsd   %xmm1, %xmm4
    maxsd   %xmm6, %xmm4

    # ---------------------------------------------------------------
    # Store the six new values into s[i] (all reads of this cell are done)
    # ---------------------------------------------------------------
    movsd   %xmm8,  0(%rdx)         # density
    movsd   %xmm13, 8(%rdx)         # x-velocity
    movsd   %xmm14, 16(%rdx)        # y-velocity
    movsd   %xmm15, 24(%rdx)        # z-velocity
    movsd   %xmm12, 32(%rdx)        # total energy per mass
    movsd   %xmm4,  40(%rdx)        # internal energy per mass

    # ---------------------------------------------------------------
    # Advance to next cell: 6 doubles for state arrays, 5 doubles for flux
    # ---------------------------------------------------------------
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
