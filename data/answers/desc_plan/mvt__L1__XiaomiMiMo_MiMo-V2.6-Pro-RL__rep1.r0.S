/*
 *  mvt — x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax, Linux.
 *
 *  void mvt(long n, double *x1, double *x2,
 *           const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n + j] * y_1[j]        (rows of A, streamed)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]        (columns of A -> loop
 *          interchanged so every stream is sequential)
 *
 *  Register map (after the prologue, kept for the whole function):
 *      rbx = n          rbp = A          r12 = x1
 *      r13 = x2         r14 = y_1        r15 = y_2
 *  Scratch (caller saved): rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
 *
 *  Inner-loop bounds (byte offsets, computed once):
 *      r8  = 8*(n & ~15)   main (16-element) limit
 *      r9  = 8*(n &  ~3)   4-element limit
 *      r10 = n & 3         tail bits (bit1 = two elements, bit0 = one)
 *  The vector loops use 256-bit packed doubles (AVX), the remainders use
 *  128-bit packed (2 elements) and 64-bit scalar (1 element) SSE2 ops, so
 *  every n >= 1 is covered exactly and no access goes past element n-1.
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                    /* keep 16-byte alignment */

        /* argument mapping into callee-saved registers */
        movq    %rdi, %rbx                  /* n    */
        movq    %rsi, %r12                  /* x1   */
        movq    %rdx, %r13                  /* x2   */
        movq    %rcx, %r14                  /* y_1  */
        movq    %r8,  %r15                  /* y_2  */
        movq    %r9,  %rbp                  /* A    */

        /* loop bounds */
        movq    %rbx, %r8
        shlq    $3, %r8                     /* 8n            */
        movq    %r8, %r9
        andq    $-32, %r9                   /* 8*(n & ~3)    */
        andq    $-128, %r8                  /* 8*(n & ~15)   */
        movq    %rbx, %r10
        andq    $3, %r10                    /* n & 3         */

/* ===================================================================
   Kernel A :  x1[i] += sum_j A[i*n + j] * y_1[j]
   Row i of A is contiguous, y_1 is contiguous -> vectorised over j.
   =================================================================== */
        movq    %rbp, %rsi                  /* walking row pointer of A */
        movq    %r12, %rdi                  /* walking &x1[i]           */
        xorq    %r11, %r11                  /* i = 0                    */

.LrowA:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %rax, %rax                  /* a = 8*j */
        testq   %r8, %r8
        jz      .Lskip16A

        /* --- 16 elements per iteration, 4 vector accumulators --- */
.Lloop16A:
        vmovupd (%rsi,%rax), %ymm4
        vmovupd 32(%rsi,%rax), %ymm5
        vmovupd 64(%rsi,%rax), %ymm6
        vmovupd 96(%rsi,%rax), %ymm7

        vmulpd  (%r14,%rax), %ymm4, %ymm4
        vmulpd  32(%r14,%rax), %ymm5, %ymm5
        vmulpd  64(%r14,%rax), %ymm6, %ymm6
        vmulpd  96(%r14,%rax), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rax
        cmpq    %r8, %rax
        jb      .Lloop16A
.Lskip16A:

        /* --- 4 elements per iteration (into ymm0) --- */
        cmpq    %r9, %rax
        jae     .Lskip4A
.Lloop4A:
        vmovupd (%rsi,%rax), %ymm4
        vmulpd  (%r14,%rax), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        cmpq    %r9, %rax
        jb      .Lloop4A
.Lskip4A:

        /* --- tails --- */
        vxorpd  %xmm12, %xmm12, %xmm12          /* 2-element accumulator */
        vxorpd  %xmm13, %xmm13, %xmm13          /* scalar accumulator    */

        testl   $2, %r10d
        jz      .Lno2A
        vmovupd (%rsi,%rax), %xmm4
        vmulpd  (%r14,%rax), %xmm4, %xmm4
        vaddpd  %xmm4, %xmm12, %xmm12
.Lno2A:

        testl   $1, %r10d
        jz      .Lno1A
        movq    %rax, %rdx                      /* offset of j = n4     */
        testl   $2, %r10d
        jz      .LoneA
        addq    $16, %rdx                       /* rem4 == 3: j = n4+2  */
.LoneA:
        vmovsd  (%rsi,%rdx), %xmm5
        vmulsd  (%r14,%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm13, %xmm13
.Lno1A:

        /* --- horizontal reduction and write-back of x1[i] --- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0             /* 4 lanes, one per j mod 4 */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0             /* [0] = full vector sum */

        vhaddpd %xmm12, %xmm12, %xmm12          /* 2-element tail        */
        vaddsd  %xmm12, %xmm0, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0            /* + original x1[i]      */
        vmovsd  %xmm0, (%rdi)

        leaq    (%rsi,%rbx,8), %rsi             /* next row of A         */
        addq    $8, %rdi                        /* next x1 element       */
        incq    %r11
        cmpq    %rbx, %r11
        jb      .LrowA

/* ===================================================================
   Kernel B :  x2[i] += sum_j A[j*n + i] * y_2[j]
   Loop interchange: stream the rows of A (outer over j) and update
   all of x2 sequentially in the inner loop.  Because the arrays never
   overlap, updating x2 element-wise keeps the j-order of additions.
   =================================================================== */
        movq    %rbp, %rsi                      /* walking row pointer  */
        movq    %r15, %rdi                      /* walking &y_2[j]      */
        xorq    %r11, %r11                      /* j = 0                */

.LrowB:
        vbroadcastsd (%rdi), %ymm0              /* y2[j] in all lanes   */

        xorq    %rax, %rax                      /* a = 8*i */
        testq   %r8, %r8
        jz      .Lskip16B

        /* --- 16 elements per iteration --- */
.Lloop16B:
        vmovupd (%rsi,%rax), %ymm1
        vmovupd 32(%rsi,%rax), %ymm3
        vmovupd 64(%rsi,%rax), %ymm5
        vmovupd 96(%rsi,%rax), %ymm7

        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm7, %ymm7

        vaddpd  (%r13,%rax), %ymm1, %ymm2
        vaddpd  32(%r13,%rax), %ymm3, %ymm4
        vaddpd  64(%r13,%rax), %ymm5, %ymm6
        vaddpd  96(%r13,%rax), %ymm7, %ymm8

        vmovupd %ymm2, (%r13,%rax)
        vmovupd %ymm4, 32(%r13,%rax)
        vmovupd %ymm6, 64(%r13,%rax)
        vmovupd %ymm8, 96(%r13,%rax)

        addq    $128, %rax
        cmpq    %r8, %rax
        jb      .Lloop16B
.Lskip16B:

        /* --- 4 elements per iteration --- */
        cmpq    %r9, %rax
        jae     .Lskip4B
.Lloop4B:
        vmovupd (%rsi,%rax), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13,%rax), %ymm1, %ymm2
        vmovupd %ymm2, (%r13,%rax)
        addq    $32, %rax
        cmpq    %r9, %rax
        jb      .Lloop4B
.Lskip4B:

        /* --- tails --- */
        testl   $2, %r10d
        jz      .Lno2B
        vmovddup (%rdi), %xmm9                  /* [y2[j], y2[j]]       */
        vmovupd (%rsi,%rax), %xmm1
        vmulpd  %xmm9, %xmm1, %xmm1
        vaddpd  (%r13,%rax), %xmm1, %xmm2
        vmovupd %xmm2, (%r13,%rax)
.Lno2B:

        testl   $1, %r10d
        jz      .Lno1B
        movq    %rax, %rdx
        testl   $2, %r10d
        jz      .LoneB
        addq    $16, %rdx
.LoneB:
        vmovsd  (%rsi,%rdx), %xmm10
        vmulsd  (%rdi), %xmm10, %xmm10
        vmovsd  (%r13,%rdx), %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vmovsd  %xmm11, (%r13,%rdx)
.Lno1B:

        leaq    (%rsi,%rbx,8), %rsi             /* next row of A        */
        addq    $8, %rdi                        /* next y_2 element     */
        incq    %r11
        cmpq    %rbx, %r11
        jb      .LrowB

        /* --- epilogue --- */
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mvt, .-mvt
