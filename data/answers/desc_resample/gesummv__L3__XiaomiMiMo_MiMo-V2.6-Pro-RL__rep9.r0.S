/* gesummv - y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 * Register usage (System V AMD64 ABI):
 *   rdi : n            r15 : n                    r10 : 8*n (row stride)
 *   xmm0: alpha  -> xmm14                         r11 : rows left
 *   xmm1: beta   -> xmm15
 *   rsi : A   (advancing row pointer)             r12 : A row pointer
 *   rdx : B   (advancing row pointer)             r13 : B row pointer
 *   rcx : tmp (advancing)                         r14 : x pointer
 *   r8  : x   (base)                              r9  : y (advancing)
 *
 * Per row i we form two dot products with x (one from A, one from B) using
 * 4 ymm accumulators each, then
 *        tmp[i]      = alpha * (A[i]*x)
 *        y[i]        = tmp[i] + beta * (B[i]*x)
 * The tail (< 16 columns) is handled with 4-wide vector work plus scalar
 * work; all loads are exactly in-bounds.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4

gesummv:
        vmovapd %xmm0, %xmm14              /* xmm14 = alpha              */
        vmovapd %xmm1, %xmm15              /* xmm15 = beta               */
        movq    %rdi,  %r15                /* r15 = n                    */
        movq    %rdi,  %r10
        shlq    $3,    %r10                /* r10 = 8*n (row stride)     */
        movq    %rdi,  %r11                /* rows remaining             */

        .p2align 4
.Lrow:
        movq    %rsi,  %r12                /* &A[i][0]                   */
        movq    %rdx,  %r13                /* &B[i][0]                   */
        movq    %r8,   %r14                /* &x[0]                      */
        movq    %r15,  %rax                /* columns remaining          */

        vxorpd  %ymm0,  %ymm0,  %ymm0      /* A*x partial accumulators   */
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4      /* B*x partial accumulators   */
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %ymm6,  %ymm6,  %ymm6
        vxorpd  %ymm7,  %ymm7,  %ymm7
        vxorpd  %xmm11, %xmm11, %xmm11     /* scalar tail (A)            */
        vxorpd  %xmm12, %xmm12, %xmm12     /* scalar tail (B)            */

        cmpq    $16, %rax
        jl      .Ltail4

        .p2align 4
.Lv16:
        vmovupd (%r12),      %ymm8
        vmovupd (%r13),      %ymm9
        vmovupd (%r14),      %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm0, %ymm0
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm4, %ymm4

        vmovupd 32(%r12),    %ymm8
        vmovupd 32(%r13),    %ymm9
        vmovupd 32(%r14),    %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm1, %ymm1
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm5, %ymm5

        vmovupd 64(%r12),    %ymm8
        vmovupd 64(%r13),    %ymm9
        vmovupd 64(%r14),    %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm2, %ymm2
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm6, %ymm6

        vmovupd 96(%r12),    %ymm8
        vmovupd 96(%r13),    %ymm9
        vmovupd 96(%r14),    %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm3, %ymm3
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm7, %ymm7

        addq    $128, %r12
        addq    $128, %r13
        addq    $128, %r14
        subq    $16,  %rax
        cmpq    $16,  %rax
        jge     .Lv16

        .p2align 4
.Ltail4:
        cmpq    $4, %rax
        jl      .Ltail1

        .p2align 4
.Lv4:
        vmovupd (%r12),   %ymm8
        vmovupd (%r13),   %ymm9
        vmovupd (%r14),   %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8,  %ymm0, %ymm0
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9,  %ymm4, %ymm4

        addq    $32, %r12
        addq    $32, %r13
        addq    $32, %r14
        subq    $4,  %rax
        cmpq    $4,  %rax
        jge     .Lv4

.Ltail1:
        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Ls1:
        vmovsd  (%r12),     %xmm8
        vmulsd  (%r14), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm11, %xmm11
        vmovsd  (%r13),     %xmm9
        vmulsd  (%r14), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm12, %xmm12

        addq    $8, %r12
        addq    $8, %r13
        addq    $8, %r14
        decq    %rax
        jnz     .Ls1

.Lreduce:
        /* ---- reduce the four A*x accumulators to one double ---- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1        /* xmm1[0] = sum          */
        vaddsd  %xmm11, %xmm1, %xmm1       /* plus scalar tail       */
        vmulsd  %xmm14, %xmm1, %xmm1       /* alpha * (A[i]*x)       */
        vmovsd  %xmm1, (%rcx)              /* tmp[i]                 */
        addq    $8, %rcx

        /* ---- reduce the four B*x accumulators to one double ---- */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm2
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2       /* plus scalar tail       */
        vmulsd  %xmm15, %xmm2, %xmm2       /* beta * (B[i]*x)        */
        vaddsd  %xmm1,  %xmm2, %xmm2       /* + alpha * (A[i]*x)     */
        vmovsd  %xmm2, (%r9)               /* y[i]                   */
        addq    $8, %r9

        /* ---- next row ---- */
        addq    %r10, %rsi
        addq    %r10, %rdx
        decq    %r11
        jnz     .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
