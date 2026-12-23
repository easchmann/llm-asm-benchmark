/* call-id: 436164 */
/* void spark_rkupdate(long n, const double *s0, double *s,
                       const double *flux, double dt, double dx,
                       double c1, double c2, double c3,
                       double smalldens, double smalle)

   rdi = n, rsi = s0, rdx = s, rcx = flux
   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

   State: 6 doubles per cell  (rho, u, v, w, etot, eint) -> 48 bytes/cell
   Flux : 5 doubles per face  (mass, mx, my, mz, E)      -> 40 bytes/face
*/

    .section .rodata
    .align 8
.Lhalf:
    .quad   0x3fe0000000000000          /* 0.5 */

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    testq       %rdi, %rdi
    jle         .Ldone

    /* fac = c3 * dt / dx */
    vmulsd      %xmm0, %xmm4, %xmm7
    vdivsd      %xmm1, %xmm7, %xmm7

    vbroadcastsd %xmm2, %ymm8               /* c1  (all lanes)  */
    vbroadcastsd %xmm3, %ymm9               /* c2  (all lanes)  */
    vbroadcastsd %xmm7, %ymm10              /* fac (all lanes)  */
    vmovsd      .Lhalf(%rip), %xmm7         /* 0.5              */
    vxorpd      %xmm15, %xmm15, %xmm15      /* 0.0              */

    xorl        %eax, %eax                  /* i = 0             */
    xorl        %r9d,  %r9d                 /* state byte offset */
    xorl        %r10d, %r10d                /* face  byte offset */

.Lloop:
    /* ---------- conserved state from s0 ---------- */
    vmovsd       (%rsi,%r9), %xmm11         /* rho0             */
    vbroadcastsd (%rsi,%r9), %ymm12
    vmulpd       8(%rsi,%r9), %ymm12, %ymm12 /* rho0*{u,v,w,E}  */

    /* ---------- conserved state from s ---------- */
    vmovsd       (%rdx,%r9), %xmm13         /* rho              */
    vbroadcastsd (%rdx,%r9), %ymm14
    vmulpd       8(%rdx,%r9), %ymm14, %ymm14 /* rho*{u,v,w,E}   */

    /* ---------- c1*U0 + c2*U ---------- */
    vmulsd      %xmm8,  %xmm11, %xmm11
    vmulsd      %xmm9,  %xmm13, %xmm13
    vaddsd      %xmm13, %xmm11, %xmm11      /* mass */

    vmulpd      %ymm8,  %ymm12, %ymm12
    vmulpd      %ymm9,  %ymm14, %ymm14
    vaddpd      %ymm14, %ymm12, %ymm12      /* {mx,my,mz,E} */

    /* ---------- flux(i+1) - flux(i) ---------- */
    vmovsd      40(%rcx,%r10), %xmm0
    vsubsd        (%rcx,%r10), %xmm0, %xmm0 /* d(mass) */
    vmovupd     48(%rcx,%r10), %ymm1
    vsubpd       8(%rcx,%r10), %ymm1, %ymm1 /* d{mx,my,mz,E} */

    /* ---------- U -= fac * dFlux ---------- */
    vmulsd      %xmm10, %xmm0, %xmm0
    vsubsd      %xmm0,  %xmm11, %xmm11      /* new mass */
    vmulpd      %ymm10, %ymm1, %ymm1
    vsubpd      %ymm1,  %ymm12, %ymm12      /* new {mx,my,mz,E} */

    /* ---------- density ---------- */
    vmaxsd      %xmm5, %xmm11, %xmm11       /* rho_new = max(mass, smalldens) */

    /* ---------- divide out the density ---------- */
    vbroadcastsd %xmm11, %ymm2
    vdivpd      %ymm2, %ymm12, %ymm12       /* lanes: u, v, w, etot */

    /* ---------- total energy (lane 3) ---------- */
    vextractf128 $1, %ymm12, %xmm3          /* {w, etot} */
    vpermilpd   $1, %xmm3, %xmm2            /* low = etot */
    vmaxsd      %xmm6, %xmm2, %xmm2         /* etot_new = max(etot, smalle) */

    /* ---------- kinetic energy: 0.5*(u^2+v^2+w^2) ---------- */
    vblendpd    $0x8, %ymm15, %ymm12, %ymm4 /* {u, v, w, 0} */
    vmulpd      %ymm4, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm1
    vaddpd      %xmm1, %xmm4, %xmm4         /* {u^2+w^2, v^2+0} */
    vpermilpd   $1, %xmm4, %xmm1
    vaddsd      %xmm1, %xmm4, %xmm4         /* u^2+v^2+w^2 */
    vmulsd      %xmm7, %xmm4, %xmm4         /* 0.5*|vel|^2 */

    /* ---------- internal energy ---------- */
    vsubsd      %xmm4, %xmm2, %xmm4
    vmaxsd      %xmm6, %xmm4, %xmm4         /* eint_new */

    /* ---------- store ---------- */
    vmovsd      %xmm11, (%rdx,%r9)          /* density  */
    vmovupd     %xmm12, 8(%rdx,%r9)         /* u, v     */
    vmovsd      %xmm3,  24(%rdx,%r9)        /* w        */
    vmovsd      %xmm2,  32(%rdx,%r9)        /* etot     */
    vmovsd      %xmm4,  40(%rdx,%r9)        /* eint     */

    addq        $48, %r9
    addq        $40, %r10
    incq        %rax
    cmpq        %rdi, %rax
    jl          .Lloop

.Ldone:
    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
