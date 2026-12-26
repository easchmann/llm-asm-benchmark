/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V AMD64 argument registers:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Per-cell pointers:
 *   r9  -> flux[5*i]      (left face; right face is r9 + 40 bytes)
 *   r10 -> s0[6*i]
 *   r11 -> s[6*i]
 */

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    test    %rdi, %rdi
    jle     .Ldone

    /* t = c3 * (dt / dx) */
    divsd   %xmm1, %xmm0          /* xmm0 = dt/dx */
    mulsd   %xmm4, %xmm0          /* xmm0 = c3*dt/dx = t */

    /* xmm1 = 0.5 (bit pattern 0x3FE0000000000000) */
    movabs  $0x3FE0000000000000, %rax
    movq    %rax, %xmm1

    mov     %rcx, %r9             /* flux pointer */
    mov     %rsi, %r10            /* s0 pointer   */
    mov     %rdx, %r11            /* s pointer    */

.Lloop:
    /* ---- density -> xmm7 ---- */
    movsd   (%r10), %xmm7         /* rho0 */
    mulsd   %xmm2, %xmm7          /* c1*rho0 */
    movsd   (%r11), %xmm15        /* rho */
    mulsd   %xmm3, %xmm15         /* c2*rho */
    addsd   %xmm15, %xmm7         /* c1*rho0 + c2*rho */
    movsd   40(%r9), %xmm15       /* flux right, mass */
    subsd   (%r9), %xmm15         /* fR - fL */
    mulsd   %xmm0, %xmm15         /* t*(fR - fL) */
    subsd   %xmm15, %xmm7         /* mass value */

    /* ---- x-momentum -> xmm9 ---- */
    movsd   8(%r10), %xmm9        /* u0 */
    mulsd   (%r10), %xmm9         /* rho0*u0 */
    mulsd   %xmm2, %xmm9          /* c1*(rho0*u0) */
    movsd   8(%r11), %xmm15       /* u */
    mulsd   (%r11), %xmm15        /* rho*u */
    mulsd   %xmm3, %xmm15         /* c2*(rho*u) */
    addsd   %xmm15, %xmm9
    movsd   48(%r9), %xmm15       /* flux right, x-mom */
    subsd   8(%r9), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm9         /* Mx value */

    /* ---- y-momentum -> xmm10 ---- */
    movsd   16(%r10), %xmm10
    mulsd   (%r10), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   16(%r11), %xmm15
    mulsd   (%r11), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm10
    movsd   56(%r9), %xmm15
    subsd   16(%r9), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm10        /* My value */

    /* ---- z-momentum -> xmm11 ---- */
    movsd   24(%r10), %xmm11
    mulsd   (%r10), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   24(%r11), %xmm15
    mulsd   (%r11), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm11
    movsd   64(%r9), %xmm15
    subsd   24(%r9), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm11        /* Mz value */

    /* ---- total energy -> xmm12 ---- */
    movsd   32(%r10), %xmm12
    mulsd   (%r10), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   32(%r11), %xmm15
    mulsd   (%r11), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm12
    movsd   72(%r9), %xmm15
    subsd   32(%r9), %xmm15
    mulsd   %xmm0, %xmm15
    subsd   %xmm15, %xmm12        /* E value */

    /* ---- finalize ---- */
    maxsd   %xmm5, %xmm7          /* rho_new = max(mass, smalldens) */
    divsd   %xmm7, %xmm9          /* u = Mx / rho_new */
    divsd   %xmm7, %xmm10         /* v = My / rho_new */
    divsd   %xmm7, %xmm11         /* w = Mz / rho_new */
    divsd   %xmm7, %xmm12         /* E = E / rho_new */
    maxsd   %xmm6, %xmm12         /* E_new = max(E, smalle) */

    /* ke = 0.5*(u*u + v*v + w*w) */
    movapd  %xmm9, %xmm13
    mulsd   %xmm13, %xmm13
    movapd  %xmm10, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm11, %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm1, %xmm13         /* 0.5 * |vel|^2 */

    /* e_new = max(E_new - ke, smalle) */
    movapd  %xmm12, %xmm15
    subsd   %xmm13, %xmm15
    maxsd   %xmm6, %xmm15

    /* ---- store six values into s[i] ---- */
    movsd   %xmm7,  (%r11)        /* density    */
    movsd   %xmm9,  8(%r11)       /* x-velocity */
    movsd   %xmm10, 16(%r11)      /* y-velocity */
    movsd   %xmm11, 24(%r11)      /* z-velocity */
    movsd   %xmm12, 32(%r11)      /* total energy */
    movsd   %xmm15, 40(%r11)      /* internal energy */

    /* advance to next cell */
    add     $40, %r9
    add     $48, %r10
    add     $48, %r11
    dec     %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
