/*  mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *      tmp = alpha * A * B
 *      D   = beta  * D + tmp * C
 *
 *  Shapes (row-major storage):
 *      A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,  tmp : ni x nj
 *
 *  System V AMD64 calling convention:
 *      rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *      xmm0 = alpha, xmm1 = beta
 *      r8 = tmp, r9 = A
 *      8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *
 *  SIMD: AVX2 (256 bit, 4 doubles per register).  No FMA, no AVX-512.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %r8                 /* saved tmp base */
        /* after 7 pushes: 64(%rsp)=B, 72(%rsp)=C, 80(%rsp)=D, (%rsp)=tmp */

        movq    %rdi, %r12          /* ni */
        movq    %rsi, %r13          /* nj */
        movq    %rdx, %r14          /* nk */
        movq    %rcx, %r15          /* nl */

/* ==================================================================== */
/*  phase 1 : tmp = alpha * A *B                                       */
/* ==================================================================== */
        movq    64(%rsp), %rbx      /* B                                   */
        movq    %r13, %r11
        shlq    $3, %r11            /* r11 = 8*nj : stride of B rows        */
        movq    %r13, %rdi
        andq    $-4, %rdi           /* njv = nj & ~3                        */
        leaq    (%rbx,%rdi,8), %rdi /* rdi = &B[0][njv]  (vector limit)     */
        leaq    (%rbx,%r13,8), %rbp /* rbp = &B[0][nj]   (tail limit)       */
        vbroadcastsd %xmm0, %ymm15  /* ymm15 = alpha, alpha, alpha, alpha   */
        xorl    %eax, %eax          /* i = 0                                */

.L1_i:
        cmpq    %r12, %rax
        jae     .L1_done
        movq    %rbx, %rdx          /* rdx = &B[0][j]                       */
        cmpq    %rdi, %rdx
        je      .L1_tail

.L1_j:
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11   /* 8 partial sums of the k-loop   */
        movq    %r9, %rsi            /* pa = &A[i][0]                      */
        movq    %rdx, %r10           /* pb = &B[0][j]                      */
        movq    %r14, %rcx
        shrq    $3, %rcx             /* nk / 8                             */
        testq   %rcx, %rcx
        je      .L1_rem

.L1_k:
        vbroadcastsd 0(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    %r11, %r10
        vbroadcastsd 8(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm5, %ymm5
        addq    %r11, %r10
        vbroadcastsd 16(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm6, %ymm6
        addq    %r11, %r10
        vbroadcastsd 24(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        addq    %r11, %r10
        vbroadcastsd 32(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm8, %ymm8
        addq    %r11, %r10
        vbroadcastsd 40(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm9, %ymm9
        addq    %r11, %r10
        vbroadcastsd 48(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm10, %ymm10
        addq    %r11, %r10
        vbroadcastsd 56(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm11, %ymm11
        addq    %r11, %r10
        addq    $64, %rsi
        decq    %rcx
        jnz     .L1_k

.L1_rem:
        movq    %r14, %rcx
        andq    $7, %rcx            /* nk & 7                              */
        testq   %rcx, %rcx
        je      .L1_sum
.L1_rk:
        vbroadcastsd (%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    $8, %rsi
        addq    %r11, %r10
        decq    %rcx
        jnz     .L1_rk

.L1_sum:
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm10, %ymm4, %ymm4
        vaddpd  %ymm11, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4      /* * alpha                       */
        vmovupd %ymm4, (%r8)               /* tmp[i][j..j+3]                */
        addq    $32, %r8
        addq    $32, %rdx
        cmpq    %rdi, %rdx
        jne     .L1_j

.L1_tail:                                   /* remaining (nj & 3) columns   */
        cmpq    %rbp, %rdx
        je      .L1_next
.L1_tj:
        movq    %r9, %rsi
        movq    %rdx, %r10
        movq    %r14, %rcx
        vxorpd  %xmm2, %xmm2, %xmm2
        testq   %rcx, %rcx
        je      .L1_td
.L1_tk:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rsi
        addq    %r11, %r10
        decq    %rcx
        jnz     .L1_tk
.L1_td:
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8)
        addq    $8, %r8
        addq    $8, %rdx
        cmpq    %rbp, %rdx
        jne     .L1_tj

.L1_next:
        leaq    (%r9,%r14,8), %r9           /* next row of A (nk columns)   */
        incq    %rax
        jmp     .L1_i

.L1_done:

/* ==================================================================== */
/*  phase 2 : D = beta*D + tmp * C                                     */
/* ==================================================================== */
        movq    72(%rsp), %rbx      /* C                                   */
        movq    80(%rsp), %r8       /* D                                   */
        movq    (%rsp), %r9         /* tmp                                 */
        movq    %r15, %r11
        shlq    $3, %r11            /* r11 = 8*nl : stride of C rows        */
        movq    %r15, %rdi
        andq    $-4, %rdi           /* nlv = nl & ~3                        */
        leaq    (%rbx,%rdi,8), %rdi /* rdi = &C[0][nlv]                     */
        leaq    (%rbx,%r15,8), %rbp /* rbp = &C[0][nl]                      */
        vbroadcastsd %xmm1, %ymm15  /* ymm15 = beta x4                      */
        xorl    %eax, %eax          /* i = 0                                */

.L2_i:
        cmpq    %r12, %rax
        jae     .L2_done
        movq    %rbx, %rdx          /* rdx = &C[0][j]                       */
        cmpq    %rdi, %rdx
        je      .L2_tail

.L2_j:
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        movq    %r9, %rsi           /* pt = &tmp[i][0]                      */
        movq    %rdx, %r10          /* pc = &C[0][j]                        */
        movq    %r13, %rcx
        shrq    $3, %rcx            /* nj / 8                               */
        testq   %rcx, %rcx
        je      .L2_rem

.L2_k:
        vbroadcastsd 0(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    %r11, %r10
        vbroadcastsd 8(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm5, %ymm5
        addq    %r11, %r10
        vbroadcastsd 16(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm6, %ymm6
        addq    %r11, %r10
        vbroadcastsd 24(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm7, %ymm7
        addq    %r11, %r10
        vbroadcastsd 32(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm8, %ymm8
        addq    %r11, %r10
        vbroadcastsd 40(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm9, %ymm9
        addq    %r11, %r10
        vbroadcastsd 48(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm10, %ymm10
        addq    %r11, %r10
        vbroadcastsd 56(%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm11, %ymm11
        addq    %r11, %r10
        addq    $64, %rsi
        decq    %rcx
        jnz     .L2_k

.L2_rem:
        movq    %r13, %rcx
        andq    $7, %rcx            /* nj & 7                               */
        testq   %rcx, %rcx
        je      .L2_sum
.L2_rk:
        vbroadcastsd (%rsi), %ymm12
        vmulpd  (%r10), %ymm12, %ymm13
        vaddpd  %ymm13, %ymm4, %ymm4
        addq    $8, %rsi
        addq    %r11, %r10
        decq    %rcx
        jnz     .L2_rk

.L2_sum:
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm10, %ymm4, %ymm4
        vaddpd  %ymm11, %ymm4, %ymm4
        vmovupd (%r8), %ymm13              /* D[i][j..j+3]                 */
        vmulpd  %ymm15, %ymm13, %ymm13
        vaddpd  %ymm4, %ymm13, %ymm13
        vmovupd %ymm13, (%r8)
        addq    $32, %r8
        addq    $32, %rdx
        cmpq    %rdi, %rdx
        jne     .L2_j

.L2_tail:                                   /* remaining (nl & 3) columns   */
        cmpq    %rbp, %rdx
        je      .L2_next
.L2_tj:
        movq    %r9, %rsi
        movq    %rdx, %r10
        movq    %r13, %rcx
        vxorpd  %xmm2, %xmm2, %xmm2
        testq   %rcx, %rcx
        je      .L2_td
.L2_tk:
        vmovsd  (%rsi), %xmm3
        vmulsd  (%r10), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rsi
        addq    %r11, %r10
        decq    %rcx
        jnz     .L2_tk
.L2_td:
        vmovsd  (%r8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %r8
        addq    $8, %rdx
        cmpq    %rbp, %rdx
        jne     .L2_tj

.L2_next:
        leaq    (%r9,%r13,8), %r9           /* next row of tmp (nj columns) */
        incq    %rax
        jmp     .L2_i

.L2_done:
        vzeroupper
        addq    $8, %rsp                    /* drop saved tmp base          */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
