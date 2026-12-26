/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux,
 *                     double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle);
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T syntax), SSE2/AVX only.
 *
 * Arguments
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Register allocation inside the loop
 *   rdi  loop counter (n)
 *   rsi  a = s0 + 48*i        rdx  b = s + 48*i
 *   rcx  fl = flux + 40*i     (fr = fl + 40)
 *   ymm0 r  = dt/dx (4x)      ymm1 c1 (4x)   ymm2 c2 (4x)  ymm3 c3 (4x)
 *   ymm4 sign mask (4x)       xmm5 smalldens  xmm6 smalle  xmm15 0.5
 *   ymm7  u[1..4] / (vx,vy,vz,e), ymm8/9/10 packed temporaries,
 *   ymm11 rho, xmm12/13/14 scalar temporaries.
 *
 * Floating point operations are performed in exactly the same order as
 * the reference C code (no FMA), so the results are bit-identical.
 *
 * Per cell, component 0 is computed in scalar form (u0[0] = a[0], us[0] = b[0]
 * have no density factor) and components 1..4 with one 4-lane AVX chunk,
 * since a[1..4], b[1..4], fl[1..4] and fr[1..4] are all contiguous in memory.
 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .p2align 4
spark_rkupdate:
        /* ---------- constants ---------- */
        vdivsd      %xmm1, %xmm0, %xmm0            /* r = dt / dx           */
        vmovddup    %xmm0, %xmm0
        vinsertf128 $1, %xmm0, %ymm0, %ymm0        /* ymm0 = r,r,r,r        */

        vmovddup    %xmm2, %xmm1                   /* xmm2 = c1             */
        vinsertf128 $1, %xmm1, %ymm1, %ymm1        /* ymm1 = c1 (4x)        */

        vmovddup    %xmm3, %xmm2                   /* xmm3 = c2             */
        vinsertf128 $1, %xmm2, %ymm2, %ymm2        /* ymm2 = c2 (4x)        */

        vmovddup    %xmm4, %xmm3                   /* xmm4 = c3             */
        vinsertf128 $1, %xmm3, %ymm3, %ymm3        /* ymm3 = c3 (4x)        */

        vmovupd     .Lsignmask(%rip), %ymm4        /* sign mask (4x)        */
        vmovsd      .Lhalf(%rip), %xmm15           /* 0.5                   */

        testq       %rdi, %rdi
        jle         .Ldone

        .p2align 4
.Lloop:
        /* ============ component 0 (density) ============ */
        vmovsd      (%rcx), %xmm12                 /* fl[0]                 */
        vmovsd      40(%rcx), %xmm13               /* fr[0]                 */
        vsubsd      %xmm12, %xmm13, %xmm13         /* fr[0]-fl[0]           */
        vmulsd      %xmm0, %xmm13, %xmm13          /* r*(fr[0]-fl[0])       */
        vxorpd      %xmm4, %xmm13, %xmm13          /* -(r*(fr[0]-fl[0]))    */
        vmulsd      %xmm3, %xmm13, %xmm13          /* c3 * ...              */
        vmovsd      (%rsi), %xmm12                 /* a[0]                  */
        vmulsd      %xmm1, %xmm12, %xmm12          /* c1*u0[0]              */
        vmovsd      (%rdx), %xmm14                 /* b[0]                  */
        vmulsd      %xmm2, %xmm14, %xmm14          /* c2*us[0]              */
        vaddsd      %xmm14, %xmm12, %xmm12         /* c1*u0+c2*us           */
        vaddsd      %xmm13, %xmm12, %xmm11         /* u[0]                  */

        /* ========= components 1..4 (4-wide AVX) ======== */
        vbroadcastsd (%rsi), %ymm9                 /* a[0]                  */
        vbroadcastsd (%rdx), %ymm10                /* b[0]                  */
        vmovupd     8(%rsi), %ymm7                 /* a[1..4]               */
        vmulpd      %ymm9, %ymm7, %ymm7            /* u0[1..4]              */
        vmovupd     8(%rdx), %ymm8                 /* b[1..4]               */
        vmulpd      %ymm10, %ymm8, %ymm8           /* us[1..4]              */
        vmovupd     48(%rcx), %ymm9                /* fr[1..4]              */
        vsubpd      8(%rcx), %ymm9, %ymm9          /* fr[1..4]-fl[1..4]     */
        vmulpd      %ymm0, %ymm9, %ymm9            /* r*(fr-fl)             */
        vxorpd      %ymm4, %ymm9, %ymm9            /* -(r*(fr-fl))          */
        vmulpd      %ymm3, %ymm9, %ymm9            /* c3*...                */
        vmulpd      %ymm1, %ymm7, %ymm7            /* c1*u0                 */
        vmulpd      %ymm2, %ymm8, %ymm8            /* c2*us                 */
        vaddpd      %ymm8, %ymm7, %ymm7            /* c1*u0 + c2*us         */
        vaddpd      %ymm9, %ymm7, %ymm7            /* u[1..4]               */

        /* ============ reconstruction of state ========== */
        vmaxsd      %xmm5, %xmm11, %xmm11          /* rho = max(u[0],smalldens) */
        vmovddup    %xmm11, %xmm11
        vinsertf128 $1, %xmm11, %ymm11, %ymm11     /* rho (4x)              */
        vdivpd      %ymm11, %ymm7, %ymm7           /* vx, vy, vz, e         */

        vmovsd      %xmm11, (%rdx)                 /* b[DENS]  = rho        */
        vmovupd     %ymm7, 8(%rdx)                 /* b[VELX..ENER]         */

        /* e = max(e, smalle) */
        vextractf128 $1, %ymm7, %xmm14             /* (vz, e)               */
        vunpckhpd   %xmm14, %xmm14, %xmm12         /* e                     */
        vmaxsd      %xmm6, %xmm12, %xmm12          /* e = max(e, smalle)    */
        vmovsd      %xmm12, 32(%rdx)               /* b[ENER]  = e          */

        /* ei = e - 0.5*(vx*vx + vy*vy + vz*vz) */
        vmulsd      %xmm7, %xmm7, %xmm13           /* vx*vx                 */
        vunpckhpd   %xmm7, %xmm7, %xmm14           /* vy                    */
        vmulsd      %xmm14, %xmm14, %xmm14         /* vy*vy                 */
        vextractf128 $1, %ymm7, %xmm11             /* vz                    */
        vmulsd      %xmm11, %xmm11, %xmm11         /* vz*vz                 */
        vaddsd      %xmm14, %xmm13, %xmm13         /* vx^2+vy^2             */
        vaddsd      %xmm11, %xmm13, %xmm13         /* + vz^2                */
        vmulsd      %xmm15, %xmm13, %xmm13         /* 0.5 * ...             */
        vsubsd      %xmm13, %xmm12, %xmm12         /* ei = e - ke           */
        vmaxsd      %xmm6, %xmm12, %xmm12          /* ei = max(ei, smalle)  */
        vmovsd      %xmm12, 40(%rdx)               /* b[EINT] = ei          */

        /* ---------- next cell ---------- */
        addq        $48, %rsi
        addq        $48, %rdx
        addq        $40, %rcx
        decq        %rdi
        jne         .Lloop

.Ldone:
        vzeroupper
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align 32
.Lsignmask:
        .quad 0x8000000000000000
        .quad 0x8000000000000000
        .quad 0x8000000000000000
        .quad 0x8000000000000000
        .align 8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
