/*  atax.S  --  y = A^T (A x)  for an m x n row-major matrix A
 *
 *  System V AMD64:  rdi = m,  rsi = n,  rdx = A,  rcx = x,  r8 = y,  r9 = tmp
 *
 *  Phase 1: tmp = A *x        (m dot products of length n)
 *  Phase 2: y   = A^T * tmp   (row outer, column blocks inner)
 *
 *  Registers kept for the whole function:
 *     rbx = 8*n (row stride of A)   r12 = m   rsi = n   rdx = A   r9 = tmp
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12                  /* r12 = m (invariant)          */
        movq    %rsi, %rbx
        shlq    $3, %rbx                    /* rbx = 8*n = stride of A      */

        /* ------------------ Phase 1: tmp = A * x ------------------ */
        movq    %r9,  %rdi                  /* rdi = tmp write pointer      */
        movq    %rdx, %r10                  /* r10 = A row pointer          */
        movq    %r12, %r13                  /* r13 = rows left              */

.Lrow:
        movq    %rcx, %r11                  /* r11 = x pointer (restart)    */

        vxorpd  %ymm0, %ymm0, %ymm0         /* 4 accumulators, 4 lanes each */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rsi, %rax
        shrq    $2, %rax                    /* rax = n >> 2  (4-dbl chunks) */
        cmpq    $4, %rax
        jb      .Lchunks

.Lunrolled:                                 /* 16 doubles per iteration     */
        vmovupd (%r10), %ymm4
        vmovupd 32(%r10), %ymm5
        vmovupd 64(%r10), %ymm6
        vmovupd 96(%r10), %ymm7
        vmovupd (%r11), %ymm8
        vmovupd 32(%r11), %ymm9
        vmovupd 64(%r11), %ymm10
        vmovupd 96(%r11), %ymm11
        vmulpd  %ymm8,  %ymm4, %ymm4
        vmulpd  %ymm9,  %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %r10
        addq    $128, %r11
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lunrolled

.Lchunks:                                   /* remaining 4-dbl chunks       */
        testq   %rax, %rax
        jz      .Ltail
.Lchunk:
        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Lchunk

.Ltail:                                     /* scalar tail: n & 3 elements  */
        vxorpd  %xmm8, %xmm8, %xmm8
        movq    %rsi, %rax
        andq    $3, %rax
        jz      .Lreduce
.Ltailloop:
        vmovsd  (%r10), %xmm4
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ltailloop

.Lreduce:                                   /* fold the 16 lane sums        */
        vaddpd  %ymm2, %ymm0, %ymm0         /* acc0 + acc2                  */
        vaddpd  %ymm3, %ymm1, %ymm1         /* acc1 + acc3                  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0         /* plus the scalar tail         */
        vmovsd  %xmm0, (%rdi)               /* tmp[i] = ...                 */
        addq    $8, %rdi                    /* r10 already at row i+1       */
        decq    %r13
        jnz     .Lrow

        /* -------------- Phase 2: y = A^T * tmp -------------- */
        movq    %rdx, %rcx                  /* rcx = A block start ptr      */
        movq    %rsi, %r10
        shrq    $3,  %r10                   /* r10 = n >> 3 (8-col blocks)  */
        testq   %r10, %r10
        jz      .Ltail4

.Lblock8:                                   /* 8 columns per block          */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

        movq    %rcx, %r11                  /* r11 = row pointer            */
        movq    %r9,  %rdi                  /* rdi  = tmp pointer           */
        movq    %r12, %rax
        shrq    $1, %rax                    /* rax  = m >> 1 (row pairs)    */
        testq   %rax, %rax
        jz      .L8odd

.L8pair:                                    /* rows i, i+1                  */
        vbroadcastsd (%rdi), %ymm2
        vbroadcastsd 8(%rdi), %ymm3
        vmovupd (%r11), %ymm6
        vmovupd 32(%r11), %ymm7
        vmulpd  %ymm2, %ymm6, %ymm6
        vmulpd  %ymm2, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd 0(%r11,%rbx,1), %ymm6
        vmovupd 32(%r11,%rbx,1), %ymm7
        vmulpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    %rbx, %r11
        addq    %rbx, %r11
        addq    $16, %rdi
        decq    %rax
        jnz     .L8pair

.L8odd:                                     /* one leftover row if m odd    */
        testq   $1, %r12
        jz      .L8store
        vbroadcastsd (%rdi), %ymm2
        vmovupd (%r11), %ymm6
        vmovupd 32(%r11), %ymm7
        vmulpd  %ymm2, %ymm6, %ymm6
        vmulpd  %ymm2, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1

.L8store:
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm0, (%r8)
        vmovupd %ymm1, 32(%r8)
        addq    $64, %r8
        addq    $64, %rcx
        decq    %r10
        jnz     .Lblock8

.Ltail4:                                    /* n & 7 columns left           */
        movq    %rsi, %rax
        andq    $7, %rax
        cmpq    $4, %rax
        jb      .Lscalar_start

        /* one 4-column block                                   */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %rcx, %r11
        movq    %r9,  %rdi
        movq    %r12, %r13
        shrq    $1, %r13
        testq   %r13, %r13
        jz      .L4odd
.L4pair:
        vbroadcastsd (%rdi), %ymm2
        vbroadcastsd 8(%rdi), %ymm3
        vmovupd (%r11), %ymm6
        vmovupd 0(%r11,%rbx,1), %ymm7
        vmulpd  %ymm2, %ymm6, %ymm6
        vmulpd  %ymm3, %ymm7, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm4, %ymm4
        addq    %rbx, %r11
        addq    %rbx, %r11
        addq    $16, %rdi
        decq    %r13
        jnz     .L4pair
.L4odd:
        testq   $1, %r12
        jz      .L4store
        vbroadcastsd (%rdi), %ymm2
        vmovupd (%r11), %ymm6
        vmulpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
.L4store:
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %rcx
        subq    $4, %rax                    /* 0..3 columns left            */

.Lscalar_start:
        movq    %rax, %r13
        testq   %r13, %r13
        jz      .Ldone

.Lcol:                                      /* one scalar column of A^T tmp */
        movq    %rcx, %r11
        movq    %r9,  %rdi
        movq    %r12, %rax
        vxorpd  %xmm0, %xmm0, %xmm0
.Lrows:
        vmovsd  (%rdi), %xmm1
        vmovsd  (%r11), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rbx, %r11
        addq    $8, %rdi
        decq    %rax
        jnz     .Lrows
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %rcx
        decq    %r13
        jnz     .Lcol

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax
