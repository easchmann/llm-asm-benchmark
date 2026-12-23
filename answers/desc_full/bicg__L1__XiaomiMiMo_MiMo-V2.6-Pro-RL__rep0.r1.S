/*  void bicg(long m, long n, const double *A, double *s,
 *            double *q, const double *p, const double *r)
 *
 *  x86-64, System V ABI, GNU assembler (AT&T), SSE2/AVX/AVX2 (no AVX-512).
 *
 *  A is n x m, row-major: A[i*m + j].
 *  s, p have m elements; q, r have n elements.
 *
 *      s[j] = 0                        for j = 0 .. m-1
 *      q[i] = sum_j A[i][j] * p[j]     for i = 0 .. n-1
 *      s[j] += r[i] * A[i][j]          for every i, every j
 *
 *  The two inner loops are fused, so every element of A is read exactly once.
 *
 *  NOTE: the horizontal reduction of the dot product must complete *before*
 *  folding in the scalar-tail accumulator with vaddsd, because a VEX-encoded
 *  scalar op destroys the upper lanes of its destination register.
 */
    .text
    .p2align 4
    .globl  bicg
    .type   bicg, @function

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* -----------------------------------------------------------------
     * registers:
     *   %rbx = m                %r11 = m >> 2  (4-wide chunks per row)
     *   %rbp = rows left        %r10 = m & 3   (scalar tail per row)
     *   %r12 = s base           %rdx = A cursor        (advances always)
     *   %r13 = p base           %rcx = s cursor        (per row)
     *   %r14 = q cursor         %rax = p cursor        (per row)
     *   %r15 = r cursor         %rsi = chunk counter   (per row)
     *   %ymm7        = r[i] broadcast
     *   %ymm0..%ymm3 = dot-product accumulators
     *   %ymm8        = dot-product scalar tail (lane 0 only)
     *
     *  The 7th parameter (r) is at 56(%rsp) after the six pushes.
     * ----------------------------------------------------------------- */
    movq    %rdi, %rbx            /* m                             */
    movq    %rsi, %rbp            /* n -> rows left                */
    movq    %rcx, %r12            /* s base                        */
    movq    %r8,  %r14            /* q cursor                      */
    movq    %r9,  %r13            /* p base                        */
    movq    56(%rsp), %r15        /* r cursor                      */

    movq    %rbx, %r11
    shrq    $2, %r11              /* chunks = m >> 2               */
    movq    %rbx, %r10
    andq    $3, %r10              /* tail = m & 3                  */

    /* =====================  s[j] = 0  ============================== */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    movq    %r11, %rsi
    testq   %rsi, %rsi
    jz      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    decq    %rsi
    jnz     .Lzero_loop
.Lzero_tail:
    movq    %r10, %rsi
    testq   %rsi, %rsi
    jz      .Lrow
.Lzero_tail_loop:
    movq    $0, 0(%rax)           /* all-zero double = 0.0         */
    addq    $8, %rax
    decq    %rsi
    jnz     .Lzero_tail_loop

    /* =================  main loop over rows  ======================= */
.Lrow:
    vbroadcastsd 0(%r15), %ymm7   /* r[i] in all four lanes        */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm8, %ymm8, %ymm8   /* tail acc: [x,0,0,0]           */
    movq    %r12, %rcx            /* s cursor                      */
    movq    %r13, %rax            /* p cursor                      */
    movq    %r11, %rsi            /* chunks left                   */

    testq   %rsi, %rsi
    jz      .Ltail                /* m < 4                         */
    cmpq    $4, %rsi
    jb      .Lchunk               /* 1..3 chunks                   */

    .p2align 4
.Lvec16:                          /* 4 chunks = 16 doubles         */
    /* ---------- chunk 0 (offset 0) -> accumulator %ymm0 ----------- */
    vmovupd 0(%rdx),  %ymm4       /* a = A[i][j..j+3]              */
    vmovupd 0(%rax),  %ymm5       /* b = p[j..j+3]                 */
    vmulpd  %ymm5, %ymm4, %ymm5   /* a*b                           */
    vaddpd  %ymm5, %ymm0, %ymm0   /* acc += a*b                    */
    vmulpd  %ymm7, %ymm4, %ymm4   /* r[i]*a                        */
    vaddpd  0(%rcx), %ymm4, %ymm6 /* s[j..] + r[i]*a               */
    vmovupd %ymm6, 0(%rcx)        /* store s                       */
    /* ---------- chunk 1 (offset 32) -> accumulator %ymm1 --------- */
    vmovupd 32(%rdx), %ymm4
    vmovupd 32(%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  32(%rcx), %ymm4, %ymm6
    vmovupd %ymm6, 32(%rcx)
    /* ---------- chunk 2 (offset 64) -> accumulator %ymm2 --------- */
    vmovupd 64(%rdx), %ymm4
    vmovupd 64(%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  64(%rcx), %ymm4, %ymm6
    vmovupd %ymm6, 64(%rcx)
    /* ---------- chunk 3 (offset 96) -> accumulator %ymm3 --------- */
    vmovupd 96(%rdx), %ymm4
    vmovupd 96(%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  96(%rcx), %ymm4, %ymm6
    vmovupd %ymm6, 96(%rcx)

    addq    $128, %rdx
    addq    $128, %rax
    addq    $128, %rcx
    subq    $4, %rsi
    cmpq    $4, %rsi
    jae     .Lvec16
    testq   %rsi, %rsi
    jz      .Ltail

    .p2align 4
.Lchunk:                          /* 1 chunk = 4 doubles           */
    vmovupd 0(%rdx), %ymm4
    vmovupd 0(%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  0(%rcx), %ymm4, %ymm6
    vmovupd %ymm6, 0(%rcx)
    addq    $32, %rdx
    addq    $32, %rax
    addq    $32, %rcx
    decq    %rsi
    jnz     .Lchunk

.Ltail:                           /* scalar tail: m & 3 elements   */
    movq    %r10, %rsi
    testq   %rsi, %rsi
    jz      .Lreduce
.Ltail_loop:
    vmovsd  0(%rdx), %xmm4        /* a = A[i][j]                   */
    vmovsd  0(%rax), %xmm5        /* p[j]                          */
    vmulsd  %xmm5, %xmm4, %xmm5   /* a*p[j]                        */
    vaddsd  %xmm5, %xmm8, %xmm8   /* tail accumulator, lane 0 only */
    vmulsd  %xmm7, %xmm4, %xmm4   /* r[i]*a  (xmm7[0] = r[i])      */
    vaddsd  0(%rcx), %xmm4, %xmm6 /* s[j] + r[i]*a                 */
    vmovsd  %xmm6, 0(%rcx)
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rsi
    jnz     .Ltail_loop

.Lreduce:                         /* fully reduce the vector part  */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   /* all 4 lanes now hold the sum  */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   /* [lo0+hi0, lo1+hi1, ...]       */
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   /* lane0 = full vector sum       */
    /* only lane 0 is used from here on, so folding in the tail now
       cannot lose anything even though vaddsd zeroes upper lanes.  */
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r14)        /* q[i]                          */

    addq    $8, %r14
    addq    $8, %r15
    decq    %rbp
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
