        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        /* Arguments:                                */
        /*   rdi = m,  rsi = n,  rdx = A             */
        /*   rcx = s,  r8  = q,  r9  = p             */
        /*   8(%rsp) = r                             */
        movq    8(%rsp), %r10

        /* -------------------------------------------------
         * 1) zero out s[0 .. m-1]  (s is undefined on entry)
         * ------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %r11              /* scratch pointer into s */
        movq    %rdi, %rax
        shrq    $2, %rax                /* m / 4 */
        jz      .Lcl_tail
.Lcl_vec:
        vmovups %ymm0, (%r11)
        addq    $32, %r11
        decq    %rax
        jnz     .Lcl_vec
.Lcl_tail:
        movq    %rdi, %rax
        andq    $3, %rax                /* m % 4 */
        jz      .Lcl_done
.Lcl_sc:
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        decq    %rax
        jnz     .Lcl_sc
.Lcl_done:

        /* -------------------------------------------------
         * 2) main loop over the n rows of A
         * ------------------------------------------------- */
        movq    %rdi, %r11
        andq    $-4, %r11               /* vectorized column limit m & ~3 */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* 4-lane dot accumulator     */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar tail accumulator    */
        vbroadcastsd (%r10), %ymm3      /* r[i] in every lane         */

        xorl    %eax, %eax              /* j = 0 */
        testq   %r11, %r11
        je      .Lsc_tail

        .p2align 4
.Lvec:
        vmovups (%rdx,%rax,8), %ymm4    /* A[i][j .. j+3]             */
        vmovups (%r9,%rax,8), %ymm5     /* p[j .. j+3]                */
        vmulpd  %ymm5, %ymm4, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2     /* dot += A[i][j..j+3] * p    */
        vmulpd  %ymm3, %ymm4, %ymm1     /* A[i][j..j+3] * r[i]        */
        vmovups (%rcx,%rax,8), %ymm0    /* s[j .. j+3]                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovups %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lvec

.Lsc_tail:
        cmpq    %rdi, %rax
        jge     .Lreduce
        .p2align 4
.Lsc:
        vmovsd  (%rdx,%rax,8), %xmm4    /* A[i][j] */
        vmovsd  (%r9,%rax,8), %xmm5     /* p[j]    */
        vmulsd  %xmm5, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7     /* dot += A[i][j]*p[j]        */
        vmulsd  %xmm3, %xmm4, %xmm1     /* A[i][j]*r[i]               */
        vmovsd  (%rcx,%rax,8), %xmm0    /* s[j]                       */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lsc

.Lreduce:
        /* horizontal reduce of ymm2, then add the scalar tail sum */
        vextractf128 $1, %ymm2, %xmm0   /* lanes 2,3 */
        vaddpd  %xmm0, %xmm2, %xmm2     /* (a0+a2, a1+a3) */
        vmovhlps %xmm2, %xmm2, %xmm0    /* lane 1 = a1+a3 */
        vaddsd  %xmm0, %xmm2, %xmm2     /* a0+a1+a2+a3 */
        vaddsd  %xmm2, %xmm7, %xmm7     /* + tail elements */
        vmovsd  %xmm7, (%r8)            /* q[i] */

        addq    $8, %r10                /* r++ */
        addq    $8, %r8                 /* q++ */
        leaq    (%rdx,%rdi,8), %rdx     /* A += one row (m columns) */
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
