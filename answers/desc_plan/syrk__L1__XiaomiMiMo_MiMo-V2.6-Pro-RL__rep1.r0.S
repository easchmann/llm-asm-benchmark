/* ------------------------------------------------------------------
 *  void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *  C : n x n, row major, row length n elements
 *  A : n x m, row major, row length m elements
 *
 *  for i in [0,n):
 *    for j in [0,i]:
 *      C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
 *
 *  Only the lower triangle of C (j <= i) is written.
 *
 *  System V AMD64: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *  Instruction set: SSE2 / AVX / AVX2 only.  No calls, no AVX-512.
 *
 * Register map
 *   rax  = rows still to process (counts down from n)
 *   r8   = strideC = 8*n      r11 = strideA = 8*m
 *   rdx  = m16 = m & ~15      rsi = m4 = m & ~3     r10 = m
 *   r12  = A0 (base of A)     r13 = C_i (current row of C)
 *   r14  = A_i (current row of A)   r15 = end of the j-loop (= A[i+1])
 *   rbx  = A_j   (current row of A for j)   rbp = &C[i][j]
 *   r9   = k index of the dot product
 *   ymm0..3 = 4 partial accumulators, ymm4/5 = vector loads,
 *   xmm12 = scalar tail sum, xmm13/xmm7 = scratch,
 *   xmm14 = alpha, xmm15 = beta
 * ------------------------------------------------------------------*/

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        /* ---------------- prologue ---------------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------------- one-time setup ---------------- */
        vmovapd %xmm0, %xmm14           /* xmm14 = alpha             */
        vmovapd %xmm1, %xmm15           /* xmm15 = beta              */

        movq    %rdx, %r13              /* r13 = C_i  = C            */
        movq    %rcx, %r12              /* r12 = A0   = A            */
        movq    %rcx, %r14              /* r14 = A_i  = A            */

        movq    %rdi, %rax              /* rax = n (row counter)     */
        leaq    (,%rdi,8), %r8          /* r8  = 8*n  (C row stride) */
        movq    %rsi, %r10              /* r10 = m                   */
        leaq    (,%rsi,8), %r11         /* r11 = 8*m (A row stride)  */
        movq    %r10, %rsi
        andq    $-4, %rsi               /* rsi = m4  = m & ~3        */
        movq    %r10, %rdx
        andq    $-16, %rdx              /* rdx = m16 = m & ~15       */

        /* ---------------- i loop (rows of C / A) ---------------- */
        .p2align 4
.Li_loop:
        leaq    (%r14,%r11), %r15       /* r15 = &A[i+1][0] : end of j loop */
        movq    %r12, %rbx              /* rbx = A_j  = &A[0][0]     */
        movq    %r13, %rbp              /* rbp = C_ij = &C[i][0]     */

        /* ------------- j loop: j = 0 .. i ------------- */
        .p2align 4
.Lj_loop:
        /* ======== dot(i,j) = sum_k A[i][k]*A[j][k] ======== */
        xorq    %r9, %r9                /* k = 0                     */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail sum = 0       */

        /* --- phase 1: blocks of 16 doubles, 4 accumulators --- */
        .p2align 4
.Lp1_loop:
        cmpq    %rdx, %r9               /* r9 >= m16 ?               */
        jge     .Lp2_loop

        vmovupd (%r14,%r9,8), %ymm4     /* A[i][k .. k+3]            */
        vmovupd (%rbx,%r9,8), %ymm5     /* A[j][k .. k+3]            */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd 32(%r14,%r9,8), %ymm4
        vmovupd 32(%rbx,%r9,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%r14,%r9,8), %ymm4
        vmovupd 64(%rbx,%r9,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2

        vmovupd 96(%r14,%r9,8), %ymm4
        vmovupd 96(%rbx,%r9,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $16, %r9
        jmp     .Lp1_loop

        /* --- phase 2: remaining vectors of 4 doubles --- */
        .p2align 4
.Lp2_loop:
        cmpq    %rsi, %r9               /* r9 >= m4 ?                */
        jge     .Lp3_loop

        vmovupd (%r14,%r9,8), %ymm4
        vmovupd (%rbx,%r9,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        addq    $4, %r9
        jmp     .Lp2_loop

        /* --- phase 3: scalar tail (0 .. 3 elements) --- */
        .p2align 4
.Lp3_loop:
        cmpq    %r10, %r9               /* r9 >= m ?                 */
        jge     .Ldot_reduce

        vmovsd  (%r14,%r9,8), %xmm13
        vmovsd  (%rbx,%r9,8), %xmm7
        vmulsd  %xmm7, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12

        incq    %r9
        jmp     .Lp3_loop

        /* ======== horizontal reduction of the accumulators ======== */
.Ldot_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     /* 4 lane sums               */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 lane sums               */
        vunpckhpd %xmm0, %xmm0, %xmm7   /* high lane -> xmm7         */
        vaddsd  %xmm7, %xmm0, %xmm0     /* one lane sum              */
        vaddsd  %xmm12, %xmm0, %xmm0    /* + scalar tail = dot       */

        /* ======== C[i][j] = beta*C[i][j] + alpha*dot ======== */
        vmovsd  (%rbp), %xmm13
        vmulsd  %xmm15, %xmm13, %xmm13  /* beta * C[i][j]            */
        vmulsd  %xmm14, %xmm0, %xmm0    /* alpha * dot               */
        vaddsd  %xmm0, %xmm13, %xmm13
        vmovsd  %xmm13, (%rbp)

        /* --- advance j --- */
        addq    %r11, %rbx              /* next row of A             */
        addq    $8, %rbp                /* next element of C[i]      */
        cmpq    %r15, %rbx
        jne     .Lj_loop

        /* --- advance i --- */
        movq    %r15, %r14              /* A_i = A[i+1]              */
        addq    %r8, %r13               /* C_i = row i+1             */
        decq    %rax
        jnz     .Li_loop

        /* ---------------- epilogue ---------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
