/*
 * heat3d(tsteps, n, A, B)        x86-64, System V AMD64, AVX2
 *
 * element (i,j,k) of X is at X + 8*((i*n + j)*n + k) = X + ps*i + rs*j + 8*k
 * with rs = 8*n (row stride, bytes) and ps = 8*n*n (plane stride, bytes).
 *
 * k is the contiguous dimension, so the k loop is SIMD vectorized (4 doubles).
 *
 * Per output point the reference evaluates, in this exact rounding order,
 *      T1 = fl(fl(A[i+1]-2*c) + A[i-1])
 *      T2 = fl(fl(A[j+1]-2*c) + A[j-1])
 *      T3 = fl(fl(A[k+1]-2*c) + A[k-1])
 *      r  = fl( fl( fl(T1+T2) + T3 ) + c )
 * Using that scaling by a power of two is exact (and commutes with rounding),
 * this is reproduced bit-for-bit by
 *      U  = fl(fl(T1+T2)+T3),   r = fl(0.125*U + c)
 * which is what the inner loops below compute.
 *
 * Register conventions (kept for the whole loop nest):
 *      %r9  = +rs            %rbx = -rs
 *      %r10 = +ps            %rbp = -ps
 *      %r11 = dst_base - src_base   (set up by each sweep)
 *      %r12 = B - A
 *      %r15 = remaining timesteps
 *      %ymm15 = 0.125
 *
 * Stack frame (after the prologue):
 *      0(%rsp)  A          8(%rsp)  B        16(%rsp) n-2
 *      24(%rsp) (n-2)/4    32(%rsp) (n-2)%4  40(%rsp) 0.125
 */

        .text

/*
 * SWEEP SRCOFF : dst(i,j,k) = heat(src(i,j,k)) for all interior points,
 * where the source array base pointer is held at SRCOFF(%rsp).
 */
        .macro  SWEEP SRCOFF
        movq    \SRCOFF()(%rsp), %rax           /* source base, i = 0   */
        addq    %r10, %rax                      /* i = 1      plane base */
        movq    24(%rsp), %rdx                  /* # of 4-wide k steps  */
        movq    32(%rsp), %rdi                  /* # of scalar k steps  */
        movq    16(%rsp), %r13                  /* i counter = n-2      */
        .p2align 4
1:      leaq    (%rax,%r9,1), %rsi              /* j = 1 row base (k=0) */
        movq    %r13, %r14                      /* j counter = n-2      */
        .p2align 4
2:      leaq    8(%rsi), %r8                    /* &src[i][j][1]        */
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      4f
        .p2align 4
3:      /* ---- 4 consecutive k points -------------------------------- */
        vmovupd -8(%r8), %ymm0          /* u[-1] : A[k-1 .. k+2]        */
        vmovupd (%r8), %ymm1            /* c     : A[k   .. k+3]        */
        vmovupd 8(%r8), %ymm2           /* u[+1] : A[k+1 .. k+4]        */
        vmovupd (%r8,%rbx,1), %ymm3     /* A[i][j-1][k .. k+3]          */
        vmovupd (%r8,%r9,1), %ymm4      /* A[i][j+1][k .. k+3]          */
        vmovupd (%r8,%rbp,1), %ymm5     /* A[i-1][j][k .. k+3]          */
        vmovupd (%r8,%r10,1), %ymm6     /* A[i+1][j][k .. k+3]          */

        vaddpd  %ymm1, %ymm1, %ymm7             /* 2*c                  */
        vsubpd  %ymm7, %ymm0, %ymm0             /* u[-1] - 2*c          */
        vaddpd  %ymm2, %ymm0, %ymm0             /* T1                   */
        vsubpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3             /* T2                   */
        vsubpd  %ymm7, %ymm5, %ymm5
        vaddpd  %ymm6, %ymm5, %ymm5             /* T3                   */
        vaddpd  %ymm3, %ymm0, %ymm0             /* T1 + T2              */
        vaddpd  %ymm5, %ymm0, %ymm0             /* U                    */
        vmulpd  %ymm15, %ymm0, %ymm0            /* 0.125 * U            */
        vaddpd  %ymm1, %ymm0, %ymm0             /* + c                  */
        vmovupd %ymm0, (%r8,%r11,1)

        addq    $32, %r8
        decq    %rcx
        jnz     3b
        .p2align 4
4:      /* ---- up to 3 leftover k points ----------------------------- */
        movq    %rdi, %rcx
        testq   %rcx, %rcx
        jz      6f
        .p2align 4
5:      vmovsd  -8(%r8), %xmm0
        vmovsd  (%r8), %xmm1
        vmovsd  8(%r8), %xmm2
        vmovsd  (%r8,%rbx,1), %xmm3
        vmovsd  (%r8,%r9,1), %xmm4
        vmovsd  (%r8,%rbp,1), %xmm5
        vmovsd  (%r8,%r10,1), %xmm6

        vaddsd  %xmm1, %xmm1, %xmm7
        vsubsd  %xmm7, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8,%r11,1)

        addq    $8, %r8
        decq    %rcx
        jnz     5b
        /* ---------------------------------------------------------- */
6:      addq    %r9, %rsi                       /* next row  (j+1)      */
        decq    %r14
        jnz     2b
        addq    %r10, %rax                      /* next plane (i+1)     */
        decq    %r13
        jnz     1b
        .endm

        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, (%rsp)                    /* A                    */
        movq    %rcx, 8(%rsp)                   /* B                    */
        movq    %rdi, %r15                      /* tsteps               */
        subq    %rdx, %rcx                      /* B - A                */
        movq    %rcx, %r12

        movq    %rsi, %r9
        shlq    $3, %r9                         /* +8n                  */
        movq    %r9, %rbx
        negq    %rbx                            /* -8n                  */
        movq    %r9, %r10
        imulq   %rsi, %r10                      /* +8n*n                */
        movq    %r10, %rbp
        negq    %rbp                            /* -8n*n                */

        leaq    -2(%rsi), %rax                  /* m = n-2              */
        movq    %rax, 16(%rsp)
        movq    %rax, %rdx
        shrq    $2, %rdx
        movq    %rdx, 24(%rsp)                  /* m/4 vectorized steps */
        andq    $3, %rax
        movq    %rax, 32(%rsp)                  /* m%4 scalar steps     */

        movabsq $0x3FC0000000000000, %rax       /* 0.125                */
        movq    %rax, 40(%rsp)
        vbroadcastsd 40(%rsp), %ymm15

        testq   %r15, %r15
        jz      .Ldone
        .p2align 4
.Ltsteps:
        /* B = heat(A) */
        movq    %r12, %r11                      /* dst - src = B - A    */
        SWEEP   0

        /* A = heat(B) */
        movq    %r12, %r11
        negq    %r11                            /* dst - src = A - B    */
        SWEEP   8

        decq    %r15
        jnz     .Ltsteps

.Ldone:
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
