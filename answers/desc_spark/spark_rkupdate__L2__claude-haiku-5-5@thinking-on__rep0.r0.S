/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV register use on entry:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Scalar SSE2, no calls, no stack use. All registers used are caller-saved.
 */

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rsi, %r8                # r8  -> s0 cell i
    mov     %rdx, %r9                # r9  -> s  cell i
    mov     %rcx, %r10               # r10 -> flux face i
    mov     %rdi, %r11               # r11 = remaining cells

    mulsd   %xmm0, %xmm4             # xmm4 = c3*dt
    movapd  %xmm4, %xmm7             # xmm7 = theta
    mov     $0x3FE0000000000000, %rax
    movq    %rax, %xmm8              # xmm8 = 0.5

.Lloop:
    # ---- component 0: mass ----
    movsd   (%r8), %xmm0             # rho0
    movsd   (%r9), %xmm4             # rho_s
    mulsd   %xmm2, %xmm0             # a*U0
    mulsd   %xmm3, %xmm4             # b*Us
    addsd   %xmm4, %xmm0
    movsd   0(%r10), %xmm14          # F-
    subsd   40(%r10), %xmm14         # F- - F+
    divsd   %xmm1, %xmm14            # -DF
    mulsd   %xmm7, %xmm14            # theta*(-DF)
    addsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm9             # rho~

    # ---- component 1: x-momentum ----
    movsd   (%r8), %xmm0
    mulsd   8(%r8), %xmm0            # U0 = rho0*vx0
    movsd   (%r9), %xmm4
    mulsd   8(%r9), %xmm4            # Us = rho_s*vx_s
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   8(%r10), %xmm14
    subsd   48(%r10), %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm10            # m_x~

    # ---- component 2: y-momentum ----
    movsd   (%r8), %xmm0
    mulsd   16(%r8), %xmm0
    movsd   (%r9), %xmm4
    mulsd   16(%r9), %xmm4
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   16(%r10), %xmm14
    subsd   56(%r10), %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm11            # m_y~

    # ---- component 3: z-momentum ----
    movsd   (%r8), %xmm0
    mulsd   24(%r8), %xmm0
    movsd   (%r9), %xmm4
    mulsd   24(%r9), %xmm4
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   24(%r10), %xmm14
    subsd   64(%r10), %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm12            # m_z~

    # ---- component 4: energy ----
    movsd   (%r8), %xmm0
    mulsd   32(%r8), %xmm0           # U0 = rho0*q0
    movsd   (%r9), %xmm4
    mulsd   32(%r9), %xmm4           # Us = rho_s*q_s
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   32(%r10), %xmm14
    subsd   72(%r10), %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm0, %xmm13            # E~

    # ---- primitive recovery ----
    maxsd   %xmm5, %xmm9             # rho+ = max(rho~, smalldens)

    movapd  %xmm10, %xmm0
    divsd   %xmm9, %xmm0             # ux = m_x~/rho+
    movapd  %xmm11, %xmm4
    divsd   %xmm9, %xmm4             # uy
    movapd  %xmm12, %xmm14
    divsd   %xmm9, %xmm14            # uz
    movapd  %xmm13, %xmm15
    divsd   %xmm9, %xmm15            # E~/rho+

    # k+ = 0.5*(ux^2 + uy^2 + uz^2)
    movapd  %xmm0, %xmm10
    mulsd   %xmm0, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm8, %xmm10            # k+

    maxsd   %xmm6, %xmm15            # q+ = max(smalle, E~/rho+)

    movapd  %xmm15, %xmm11
    subsd   %xmm10, %xmm11           # q+ - k+
    maxsd   %xmm6, %xmm11            # e+ = max(smalle, q+ - k+)

    # ---- store s[6i+0..5] = rho+, u+, q+, e+ ----
    movsd   %xmm9, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm4, 16(%r9)
    movsd   %xmm14, 24(%r9)
    movsd   %xmm15, 32(%r9)
    movsd   %xmm11, 40(%r9)

    add     $48, %r8
    add     $48, %r9
    add     $40, %r10
    dec     %r11
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
