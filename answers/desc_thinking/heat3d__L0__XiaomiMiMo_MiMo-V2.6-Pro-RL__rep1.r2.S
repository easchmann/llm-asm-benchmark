/*
 * heat3d(tsteps, n, A, B)        x86-64, System V AMD64, AVX2
 *
 * element (i,j,k) of X is at X + 8*((i*n + j)*n + k) = X + ps*i + rs*j + 8*k
 * with rs = 8*n (row stride, bytes) and ps = 8*n*n (plane stride, bytes).
 *
 * k is the contiguous dimension, so the k loop is SIMD vectorized (4 doubles).
 *
 * Per output point the reference evaluates
 *   r = ((0.125*Ti + 0.125*Tj) + 0.125*Tk) + c
 *   Ti = ((A[i+1] - 2*c) + A[i-1])
 *   Tj = ((A[i,j+1] - 2*c) + A[i,j-1])
 *   Tk = ((A[i,j,k+1] - 2*c) + A[i,j,k-1])
 * and the inner loops below reproduce this op-for-op.
 *
 * Registers used throughout the loop nest:
 *      %r9  = +rs            %rbx = -rs
 *      %r10 = +ps            %rbp = -ps
 *      %r11 = dst_base - src_base   (set up by each sweep)
 *      %r12 = B - A
 *      %r15 = remaining timesteps
 *      %ymm15 = 0.125 (all lanes)
 *
 * Stack frame (after the prologue):
 *      0(%rsp)  A          8(%rsp)  B        16(%rsp) n-2
 *      24(%rsp) (n-2)/4    32(%rsp) (n-2)%4  40(%rsp) 0.125
 */

        .text

/*
 * SWEEP SRCOFF : dst(i,j,k) = heat(src(i,j,k)) for all interior points,
 * where the source array base pointer is held at SRCOFF(%rsp).
 *
 * NOTE: both the i and the j loop counters are independent copies of the
 * constant n-2 held at 16(%rsp); they must never share one register.
 */
        .macro  SWEEP SRCOFF
        movq    \SRCOFF(%rsp), %rax             /* source base            */
        addq    %r10, %rax                      /* i = 1 plane base       */
        movq    24(%rsp), %rdx                  /* # of 4-wide k steps    */
        movq    32(%rsp), %rdi                  /* # of scalar k steps    */
        movq    16(%rsp), %r13                  /* i counter = n-2        */
        .p2align 4
1:      leaq    (%rax,%r9,1), %rsi              /* j = 1 row base (k=0)   */
        movq    16(%rsp), %r14                  /* j counter = n-2        */
        .p2align 4
2:      leaq    8(%rsi), %r8                    /* &src[i][j][1]          */
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      4f
        .p2align 4
3:      /* ---- 4 consecutive k points -------------------------------- */
        vmovupd -8(%r8), %ymm0          /* A[i][j][k-1] for the 4 points  */
        vmovupd (%r8), %ymm1            /* c        : A[i][j][k]          */
        vmovupd 8(%r8), %ymm2           /* A[i][j][k+1] for the 4 points  */
        vmovupd (%r8,%rbp,1), %ymm3     /* A[i-1][j][k]                   */
        vmovupd (%r8,%r10,1), %ymm4     /* A[i+1][j][k]                   */
        vmovupd (%r8,%rbx,1), %ymm5     /* A[i][j-1][k]                   */
        vmovupd (%r8,%r9,1), %ymm6      /* A[i][j+1][k]                   */

        vaddpd  %ymm1, %ymm1, %ymm7             /* 2*c                    */

        vsubpd  %ymm7, %ymm4, %ymm8             /* A[i+1] - 2*c           */
        vaddpd  %ymm3, %ymm8, %ymm8             /* Ti                     */
        vsubpd  %ymm7, %ymm6, %ymm9
        vaddpd  %ymm5, %ymm9, %ymm9             /* Tj                     */
        vsubpd  %ymm7, %ymm2, %ymm10
        vaddpd  %ymm0, %ymm10, %ymm10           /* Tk                     */

        vmulpd  %ymm15, %ymm8, %ymm8            /* 0.125 * Ti             */
        vmulpd  %ymm15, %ymm9, %ymm9            /* 0.125 * Tj             */
        vmulpd  %ymm15, %ymm10, %ymm10          /* 0.125 * Tk             */

        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm1, %ymm8, %ymm8             /* + c                    */
        vmovupd %ymm8, (%r8,%r11,1)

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
        vmovsd  (%r8,%rbp,1), %xmm3
        vmovsd  (%r8,%r10,1), %xmm4
        vmovsd  (%r8,%rbx,1), %xmm5
        vmovsd  (%r8,%r9,1), %xmm6

        vaddsd  %xmm1, %xmm1, %xmm7

        vsubsd  %xmm7, %xmm4, %xmm8
        vaddsd  %xmm3, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm6, %xmm9
        vaddsd  %xmm5, %xmm9, %xmm9
        vsubsd  %xmm7, %xmm2, %xmm10
        vaddsd  %xmm0, %xmm10, %xmm10

        vmulsd  %xmm15, %xmm8, %xmm8
        vmulsd  %xmm15, %xmm9, %xmm9
        vmulsd  %xmm15, %xmm10, %xmm10

        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm1, %xmm8, %xmm8
        vmovsd  %xmm8, (%r8,%r11,1)

        addq    $8, %r8
        decq    %rcx
        jnz     5b
        /* ---------------------------------------------------------- */
6:      addq    %r9, %rsi                       /* next row  (j+1)        */
        decq    %r14
        jnz     2b
        addq    %r10, %rax                      /* next plane (i+1)       */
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
        movq    %rdx, (%rsp)                    /* A                      */
        movq    %rcx, 8(%rsp)                   /* B                      */
        movq    %rdi, %r15                      /* tsteps                 */
        subq    %rdx, %rcx                      /* B - A                  */
        movq    %rcx, %r12

        movq    %rsi, %r9
        shlq    $3, %r9                         /* +8n                    */
        movq    %r9, %rbx
        negq    %rbx                            /* -8n                    */
        movq    %r9, %r10
        imulq   %rsi, %r10                      /* +8n*n                  */
        movq    %r10, %rbp
        negq    %rbp                            /* -8n*n                  */

        leaq    -2(%rsi), %rax                  /* m = n-2                */
        movq    %rax, 16(%rsp)
        movq    %rax, %rdx
        shrq    $2, %rdx
        movq    %rdx, 24(%rsp)                  /* m/4 vectorized steps   */
        andq    $3, %rax
        movq    %rax, 32(%rsp)                  /* m%4 scalar steps       */

        movabsq $0x3FC0000000000000, %rax       /* 0.125                  */
        movq    %rax, 40(%rsp)
        vbroadcastsd 40(%rsp), %ymm15

        testq   %r15, %r15
        jz      .Ldone
        .p2align 4
.Ltsteps:
        /* B = heat(A) */
        movq    %r12, %r11                      /* dst - src = B - A      */
        SWEEP   0

        /* A = heat(B) */
        movq    %r12, %r11
        negq    %r11                            /* dst - src = A - B      */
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
