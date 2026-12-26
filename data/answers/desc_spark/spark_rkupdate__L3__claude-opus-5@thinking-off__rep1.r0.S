        .text
        .section .rodata
        .align 8
.LChalf:
        .quad   0x3fe0000000000000      /* 0.5 */

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        .cfi_startproc
        testq   %rdi, %rdi
        jle     .Ldone

        /* f = c3 * (dt / dx) */
        vdivsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0

        vmovddup %xmm0, %xmm15          /* f  | f  */
        vmovddup %xmm2, %xmm14          /* c1 | c1 */
        vmovddup %xmm3, %xmm13          /* c2 | c2 */
        /* %xmm5 = smalldens, %xmm6 = smalle */

        vmovsd  .LChalf(%rip), %xmm7
        vmovapd %xmm7, %xmm10           /* keep 0.5 in xmm10 */

        xorl    %eax, %eax              /* i */
        xorl    %r8d, %r8d              /* 48*i */
        xorl    %r9d, %r9d              /* 40*i */

.Lloop:
        /* ---------- conserved from s0 ---------- */
        vmovddup (%rsi,%r8), %xmm7              /* d0 | d0 */
        vmovupd 8(%rsi,%r8), %xmm8              /* vx0 | vy0 */
        vmovupd 24(%rsi,%r8), %xmm9             /* vz0 | e0  */
        vmulpd  %xmm7, %xmm8, %xmm8             /* d0*vx0 | d0*vy0 */
        vmulpd  %xmm7, %xmm9, %xmm9             /* d0*vz0 | d0*e0  */

        /* ---------- conserved from s ---------- */
        vmovddup (%rdx,%r8), %xmm11             /* d | d */
        vmovupd 8(%rdx,%r8), %xmm12             /* vx | vy */
        vmovupd 24(%rdx,%r8), %xmm3             /* vz | e  */
        vmulpd  %xmm11, %xmm12, %xmm12
        vmulpd  %xmm11, %xmm3, %xmm3

        /* ---------- c1*U0 + c2*U ---------- */
        vmulpd  %xmm14, %xmm7, %xmm0
        vmulpd  %xmm13, %xmm11, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0             /* mass in lane0 */

        vmulpd  %xmm14, %xmm8, %xmm1
        vmulpd  %xmm13, %xmm12, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1             /* mx | my */

        vmulpd  %xmm14, %xmm9, %xmm2
        vmulpd  %xmm13, %xmm3, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2             /* mz | en */

        /* ---------- flux difference ---------- */
        vmovsd  40(%rcx,%r9), %xmm7
        vsubsd  (%rcx,%r9), %xmm7, %xmm7        /* dF mass */
        vmovupd 48(%rcx,%r9), %xmm8
        vsubpd  8(%rcx,%r9), %xmm8, %xmm8       /* dF x | dF y */
        vmovupd 64(%rcx,%r9), %xmm9
        vsubpd  24(%rcx,%r9), %xmm9, %xmm9      /* dF z | dF e */

        vmulsd  %xmm15, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm0, %xmm0             /* mass */
        vmulpd  %xmm15, %xmm8, %xmm8
        vsubpd  %xmm8, %xmm1, %xmm1             /* px | py */
        vmulpd  %xmm15, %xmm9, %xmm9
        vsubpd  %xmm9, %xmm2, %xmm2             /* pz | E */

        /* ---------- density ---------- */
        vmaxsd  %xmm5, %xmm0, %xmm0             /* rho = max(mass, smalldens) */
        vmovsd  %xmm0, (%rdx,%r8)

        vmovddup %xmm0, %xmm4                   /* rho | rho */
        vdivpd  %xmm4, %xmm1, %xmm1             /* vx | vy */
        vdivpd  %xmm4, %xmm2, %xmm2             /* vz | etot_raw */

        vmovupd %xmm1, 8(%rdx,%r8)
        vmovsd  %xmm2, 24(%rdx,%r8)

        vunpckhpd %xmm2, %xmm2, %xmm4           /* etot_raw */
        vmaxsd  %xmm6, %xmm4, %xmm4             /* etot */
        vmovsd  %xmm4, 32(%rdx,%r8)

        /* kinetic energy */
        vmulpd  %xmm1, %xmm1, %xmm1             /* vx^2 | vy^2 */
        vmulsd  %xmm2, %xmm2, %xmm2             /* vz^2 */
        vunpckhpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm10, %xmm1, %xmm1            /* 0.5*v^2 */
        vsubsd  %xmm1, %xmm4, %xmm4
        vmaxsd  %xmm6, %xmm4, %xmm4             /* eint */
        vmovsd  %xmm4, 40(%rdx,%r8)

        addq    $48, %r8
        addq    $40, %r9
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Ldone:
        ret
        .cfi_endproc
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
