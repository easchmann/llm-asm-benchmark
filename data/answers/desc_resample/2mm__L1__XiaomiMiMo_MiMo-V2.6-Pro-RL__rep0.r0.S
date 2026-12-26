/*
 * mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *   tmp = alpha * A * B    (A:nixnk, B:nkxnj, tmp:nixnj)
 *   D   = beta * D + tmp * C   (C:njxnl, D:nixnl), all row-major doubles.
 *
 * System V AMD64 ABI:  rdi,rsi,rdx,rcx = ni,nj,nk,nl ; xmm0 = alpha ; xmm1 = beta
 *                      r8 = tmp ; r9 = A ; stack: 8=B, 16=C, 24=D
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ------------------------- prologue ------------------------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        /* frame layout (offsets from current %rsp):
             0 = ni        8 = nj       16 = nk      24 = nl
            32 = tmp      40 = A        48 = B       56 = C
            64 = D        72 = alpha    80 = beta                       */
        movq    %rdi, 0(%rsp)
        movq    %rsi, 8(%rsp)
        movq    %rdx, 16(%rsp)
        movq    %rcx, 24(%rsp)
        movq    %r8,  32(%rsp)
        movq    %r9,  40(%rsp)
        movq    152(%rsp), %rax                 /* B */
        movq    %rax, 48(%rsp)
        movq    160(%rsp), %rax                 /* C */
        movq    %rax, 56(%rsp)
        movq    168(%rsp), %rax                 /* D */
        movq    %rax, 64(%rsp)
        movsd   %xmm0, 72(%rsp)                 /* alpha */
        movsd   %xmm1, 80(%rsp)                 /* beta  */

/* ====================================================================
   Phase 1 :  tmp = alpha * A * B
   x = A (row stride nk*8), y = B (row stride nj*8), out = tmp
   ==================================================================== */
        movq    0(%rsp), %r15                   /* rows left          */
        movq    8(%rsp), %r13
        leaq    0(,%r13,8), %r13                /* r13 = nj*8         */
        movq    16(%rsp), %r14
        leaq    0(,%r14,8), %r14                /* r14 = nk*8         */
        movq    40(%rsp), %rbp                  /* x  = A             */
        movq    48(%rsp), %r12                  /* y  = B             */
        movq    32(%rsp), %rbx                  /* out = tmp          */
        vbroadcastsd 72(%rsp), %ymm10           /* s  = alpha         */

        movq    8(%rsp), %rax
        andq    $-8, %rax                       /* nj & ~7            */
        leaq    0(,%rax,8), %rsi                /* 8-wide loop end    */

p1_i:   cmpq    $4, %r15
        jb      p1_core_done
        xorq    %rdi, %rdi                      /* col byte offset    */
p1_j:   cmpq    %rsi, %rdi
        jae     p1_j_end

        /* k-loop pointers: 4 rows of A and a walker in B */
        movq    %rbp, %rdx                      /* a0 */
        leaq    (%rbp,%r14), %r8                /* a1 */
        leaq    (%r8,%r14), %r9                 /* a2 */
        leaq    (%r9,%r14), %r10                /* a3 */
        leaq    (%r12,%rdi), %r11               /* b walker           */
        movq    16(%rsp), %rcx                  /* k counter (=nk>=1) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

p1_k:
        vmovupd  0(%r11), %ymm14                /* B[k][j0 .. j0+3]   */
        vmovupd 32(%r11), %ymm15                /* B[k][j0+4 .. j0+7] */

        vbroadcastsd  0(%rdx), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm4, %ymm4

        vbroadcastsd  0(%r8), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm5, %ymm5

        vbroadcastsd  0(%r9), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm6, %ymm6

        vbroadcastsd  0(%r10), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm7, %ymm7

        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jnz     p1_k

        /* tmp[i][j] = alpha * acc */
        leaq    (%rbx,%rdi), %rax               /* row i0   */
        leaq    (%rax,%r13), %r8                /* row i0+1 */
        leaq    (%r8,%r13), %r9                 /* row i0+2 */
        leaq    (%r9,%r13), %r10                /* row i0+3 */
        vmulpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm10, %ymm1, %ymm1
        vmulpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm10, %ymm3, %ymm3
        vmulpd  %ymm10, %ymm4, %ymm4
        vmulpd  %ymm10, %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm7, %ymm7
        vmovupd %ymm0,  0(%rax)
        vmovupd %ymm4, 32(%rax)
        vmovupd %ymm1,  0(%r8)
        vmovupd %ymm5, 32(%r8)
        vmovupd %ymm2,  0(%r9)
        vmovupd %ymm6, 32(%r9)
        vmovupd %ymm3,  0(%r10)
        vmovupd %ymm7, 32(%r10)

        addq    $64, %rdi
        jmp     p1_j
p1_j_end:
        leaq    (%rbp,%r14,4), %rbp              /* next row block (x)   */
        leaq    (%rbx,%r13,4), %rbx              /* next row block (out) */
        subq    $4, %r15
        jmp     p1_i

p1_core_done:
        /* ------------- scalar tails of phase 1 -------------
           rows [0, ni&~3) x cols [nj&~7, nj)  and
           rows [ni&~3, ni) x cols [0, nj)                      */
        movq    8(%rsp), %r13
        leaq    0(,%r13,8), %r13                /* r13 = nj*8     */
        movq    16(%rsp), %r14
        leaq    0(,%r14,8), %r14                /* r14 = nk*8     */
        movq    40(%rsp), %rbp                  /* A              */
        movq    48(%rsp), %r12                  /* B              */
        movq    32(%rsp), %rbx                  /* tmp            */
        movq    8(%rsp), %r8
        andq    $-8, %r8                        /* jmain = nj&~7  */
        movq    0(%rsp), %r9
        andq    $-4, %r9                        /* i4 = ni&~3     */
        movq    0(%rsp), %rdx                   /* i limit = ni   */
        movq    8(%rsp), %rcx                   /* j limit = nj   */
        xorq    %rdi, %rdi                      /* i = 0          */
p1_t_i: cmpq    %rdx, %rdi
        jae     p1_tail_done
        movq    %r8, %rsi                       /* j = jmain      */
        cmpq    %r9, %rdi
        jb      p1_t_j                          /* i < i4 ? keep  */
        xorl    %esi, %esi                      /* j = 0          */
p1_t_j: cmpq    %rcx, %rsi
        jae     p1_t_inext
        movq    %rdi, %rax
        imulq   %r14, %rax
        leaq    (%rbp,%rax), %r10               /* &A[i][0]       */
        leaq    (%r12,%rsi,8), %r11             /* &B[0][j]       */
        movq    16(%rsp), %rax                  /* k counter      */
        xorpd   %xmm0, %xmm0
p1_t_k: movsd   (%r10), %xmm1
        mulsd   (%r11), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        decq    %rax
        jnz     p1_t_k
        movq    %rdi, %rax
        imulq   %r13, %rax
        leaq    (%rbx,%rax), %r10               /* &tmp[i][j]     */
        mulsd   72(%rsp), %xmm0                 /* alpha * sum    */
        movsd   %xmm0, (%r10,%rsi,8)
        incq    %rsi
        jmp     p1_t_j
p1_t_inext:
        incq    %rdi
        jmp     p1_t_i

p1_tail_done:
/* ====================================================================
   Phase 2 :  D = beta * D + tmp * C
   x = tmp (row stride nj*8), y = C (row stride nl*8), out = D
   ==================================================================== */
        movq    0(%rsp), %r15                   /* rows left            */
        movq    24(%rsp), %r13
        leaq    0(,%r13,8), %r13                /* r13 = nl*8           */
        movq    8(%rsp), %r14
        leaq    0(,%r14,8), %r14                /* r14 = nj*8           */
        movq    32(%rsp), %rbp                  /* x = tmp              */
        movq    56(%rsp), %r12                  /* y = C                */
        movq    64(%rsp), %rbx                  /* out = D              */
        vbroadcastsd 80(%rsp), %ymm11           /* w = beta             */

        movq    24(%rsp), %rax
        andq    $-8, %rax                       /* nl & ~7              */
        leaq    0(,%rax,8), %rsi                /* 8-wide loop end      */

p2_i:   cmpq    $4, %r15
        jb      p2_core_done
        xorq    %rdi, %rdi
p2_j:   cmpq    %rsi, %rdi
        jae     p2_j_end

        movq    %rbp, %rdx
        leaq    (%rbp,%r14), %r8
        leaq    (%r8,%r14), %r9
        leaq    (%r9,%r14), %r10
        leaq    (%r12,%rdi), %r11
        movq    8(%rsp), %rcx                   /* k counter = nj (>=1) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

p2_k:
        vmovupd  0(%r11), %ymm14                /* C[k][j0 .. j0+3]     */
        vmovupd 32(%r11), %ymm15                /* C[k][j0+4 .. j0+7]   */

        vbroadcastsd  0(%rdx), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm4, %ymm4

        vbroadcastsd  0(%r8), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm5, %ymm5

        vbroadcastsd  0(%r9), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm6, %ymm6

        vbroadcastsd  0(%r10), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm13, %ymm12
        vaddpd  %ymm12, %ymm7, %ymm7

        addq    $8, %rdx
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jnz     p2_k

        /* D[i][j] = beta * D[i][j] + acc */
        leaq    (%rbx,%rdi), %rax               /* row i0   */
        leaq    (%rax,%r13), %r8                /* row i0+1 */
        leaq    (%r8,%r13), %r9                 /* row i0+2 */
        leaq    (%r9,%r13), %r10                /* row i0+3 */

        vmovupd  0(%rax), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm0, %ymm13, %ymm13
        vmovupd  %ymm13,  0(%rax)
        vmovupd 32(%rax), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm4, %ymm13, %ymm13
        vmovupd  %ymm13, 32(%rax)

        vmovupd  0(%r8), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm1, %ymm13, %ymm13
        vmovupd  %ymm13,  0(%r8)
        vmovupd 32(%r8), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm5, %ymm13, %ymm13
        vmovupd  %ymm13, 32(%r8)

        vmovupd  0(%r9), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm2, %ymm13, %ymm13
        vmovupd  %ymm13,  0(%r9)
        vmovupd 32(%r9), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm6, %ymm13, %ymm13
        vmovupd  %ymm13, 32(%r9)

        vmovupd  0(%r10), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm3, %ymm13, %ymm13
        vmovupd  %ymm13,  0(%r10)
        vmovupd 32(%r10), %ymm13
        vmulpd   %ymm11, %ymm13, %ymm13
        vaddpd   %ymm7, %ymm13, %ymm13
        vmovupd  %ymm13, 32(%r10)

        addq    $64, %rdi
        jmp     p2_j
p2_j_end:
        leaq    (%rbp,%r14,4), %rbp
        leaq    (%rbx,%r13,4), %rbx
        subq    $4, %r15
        jmp     p2_i

p2_core_done:
        /* ------------- scalar tails of phase 2 -------------
           rows [0, ni&~3) x cols [nl&~7, nl)  and
           rows [ni&~3, ni) x cols [0, nl)                      */
        movq    24(%rsp), %r13
        leaq    0(,%r13,8), %r13                /* r13 = nl*8      */
        movq    8(%rsp), %r14
        leaq    0(,%r14,8), %r14                /* r14 = nj*8      */
        movq    32(%rsp), %rbp                  /* tmp             */
        movq    56(%rsp), %r12                  /* C               */
        movq    64(%rsp), %rbx                  /* D               */
        movq    24(%rsp), %r8
        andq    $-8, %r8                        /* jmain = nl&~7   */
        movq    0(%rsp), %r9
        andq    $-4, %r9                        /* i4 = ni&~3      */
        movq    0(%rsp), %rdx                   /* i limit = ni    */
        movq    24(%rsp), %rcx                  /* j limit = nl    */
        xorq    %rdi, %rdi
p2_t_i: cmpq    %rdx, %rdi
        jae     p2_tail_done
        movq    %r8, %rsi                       /* j = jmain       */
        cmpq    %r9, %rdi
        jb      p2_t_j
        xorl    %esi, %esi                      /* j = 0           */
p2_t_j: cmpq    %rcx, %rsi
        jae     p2_t_inext
        movq    %rdi, %rax
        imulq   %r14, %rax
        leaq    (%rbp,%rax), %r10               /* &tmp[i][0]      */
        leaq    (%r12,%rsi,8), %r11             /* &C[0][j]        */
        movq    8(%rsp), %rax                   /* k counter (nj)  */
        xorpd   %xmm0, %xmm0
p2_t_k: movsd   (%r10), %xmm1
        mulsd   (%r11), %xmm1
        addsd   %xmm1, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        decq    %rax
        jnz     p2_t_k
        movq    %rdi, %rax
        imulq   %r13, %rax
        leaq    (%rbx,%rax), %r10               /* &D[i][j]        */
        movsd   (%r10,%rsi,8), %xmm2
        mulsd   80(%rsp), %xmm2                 /* beta * D        */
        addsd   %xmm0, %xmm2                    /* + sum           */
        movsd   %xmm2, (%r10,%rsi,8)
        incq    %rsi
        jmp     p2_t_j
p2_t_inext:
        incq    %rdi
        jmp     p2_t_i

p2_tail_done:
        /* ------------------------- epilogue ------------------------- */
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
