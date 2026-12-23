/*
 * gesummv — for each i:
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * A, B: n x n row-major matrices (element (i,j) at i*n+j), tmp/x/y: n elements.
 *
 * System V AMD64 ABI:  n=%rdi  alpha=%xmm0  beta=%xmm1  A=%rsi  B=%rdx
 *                      tmp=%rcx  x=%r8  y=%r9
 *
 * Registers:
 *   rdi = n (never modified)
 *   r15 = 8*n  (row stride of A and B)          [callee-saved, saved below]
 *   rsi = pointer to current row of A            (+= r15 per row)
 *   rdx = pointer to current row of B            (+= r15 per row)
 *   rcx = write pointer for tmp                  (+= 8 per row)
 *   r8  = base of x (constant)
 *   r9  = write pointer for y                    (+= 8 per row)
 *   rbx = rows remaining (n .. 0)                [callee-saved, saved below]
 *   rax/r10/r11 = walk pointers into row A / row B / x   (reset each row)
 *   r13 = elements remaining in the current row  [callee-saved, saved below]
 *   (%rsp) = alpha, 8(%rsp) = beta   (rsp is 16-byte aligned)
 *
 *   ymm0..ymm3 : A-dot accumulators, 4 independent chains (4 doubles each)
 *   ymm4..ymm7 : B-dot accumulators, 4 independent chains
 *   ymm8/ymm9  : scratch for A/B blocks, ymm10 : scratch for x block
 *   xmm11/xmm12: scalar accumulators for the tail elements
 *   xmm13/xmm14: scalar temporaries in the tail
 *   xmm15      : horizontal-reduction scratch
 *
 * Inner loop decomposition:  n = 16*a + 4*b + c  (a,b,c >= 0, c <= 3)
 *   loop 1 : a  steps of 16 elements -> accumulator groups 0..3
 *   loop 2 : b  steps of  4 elements -> accumulator group 0
 *   loop 3 : c  steps of  1 element  -> scalar accumulators
 * Each j in [0,n) is visited exactly once, no load ever leaves an array.
 * Only vmovupd (unaligned) loads are used, so no alignment is assumed.
 * No FMA is used; products are rounded before accumulation.
 */

        .text
        .p2align 4,,15
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        pushq   %r13
        pushq   %r15
        subq    $16, %rsp               /* alpha at (%rsp), beta at 8(%rsp) */
        vmovsd  %xmm0, (%rsp)           /* alpha */
        vmovsd  %xmm1, 8(%rsp)          /* beta  */

        leaq    (,%rdi,8), %r15         /* 8*n = byte stride of one matrix row */
        movq    %rdi, %rbx              /* rows remaining = n (>= 1) */

        .p2align 4
.Lrow:
        movq    %rsi, %rax              /* walk pointer into row of A */
        movq    %rdx, %r10              /* walk pointer into row of B */
        movq    %r8,  %r11              /* walk pointer into x        */
        movq    %rdi, %r13              /* elements remaining = n     */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm11, %xmm11, %xmm11
        vxorpd  %xmm12, %xmm12, %xmm12

        .p2align 4
.Lvec16:
        cmpq    $16, %r13
        jl      .Lvec4

        /* block 0: j .. j+3  ->  acc groups 0 */
        vmovupd 0(%rax), %ymm8
        vmovupd 0(%r11), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd 0(%r10), %ymm9
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4

        /* block 1: j+4 .. j+7  ->  acc groups 1 */
        vmovupd 32(%rax), %ymm8
        vmovupd 32(%r11), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd 32(%r10), %ymm9
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5

        /* block 2: j+8 .. j+11  ->  acc groups 2 */
        vmovupd 64(%rax), %ymm8
        vmovupd 64(%r11), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd 64(%r10), %ymm9
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6

        /* block 3: j+12 .. j+15  ->  acc groups 3 */
        vmovupd 96(%rax), %ymm8
        vmovupd 96(%r11), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd 96(%r10), %ymm9
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7

        addq    $128, %rax
        addq    $128, %r10
        addq    $128, %r11
        subq    $16, %r13
        jmp     .Lvec16

        .p2align 4
.Lvec4:
        cmpq    $4, %r13
        jl      .Lscalar

        vmovupd 0(%rax), %ymm8
        vmovupd 0(%r11), %ymm10
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd 0(%r10), %ymm9
        vmulpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4

        addq    $32, %rax
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %r13
        jmp     .Lvec4

        .p2align 4
.Lscalar:
        cmpq    $1, %r13
        jl      .Lreduce

        vmovsd  0(%rax), %xmm13
        vmovsd  0(%r11), %xmm14
        vmulsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11

        vmovsd  0(%r10), %xmm13
        vmulsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12

        addq    $8, %rax
        addq    $8, %r10
        addq    $8, %r11
        subq    $1, %r13
        jmp     .Lscalar

        .p2align 4
.Lreduce:
        /* dotA = sum of accumulator groups 0..3 plus scalar tail */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm15
        vaddpd  %xmm15, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm15
        vaddsd  %xmm15, %xmm0, %xmm15
        vaddsd  %xmm11, %xmm15, %xmm11   /* dotA */
        vmovsd  %xmm11, (%rcx)           /* tmp[i] = dotA */

        /* dotB = sum of accumulator groups 0..3 plus scalar tail */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm15
        vaddpd  %xmm15, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm15
        vaddsd  %xmm15, %xmm4, %xmm15
        vaddsd  %xmm12, %xmm15, %xmm12   /* dotB */

        /* y[i] = alpha * dotA + beta * dotB */
        vmulsd  (%rsp), %xmm11, %xmm11
        vmulsd  8(%rsp), %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm13
        vmovsd  %xmm13, (%r9)

        addq    %r15, %rsi               /* next row of A */
        addq    %r15, %rdx               /* next row of B */
        addq    $8, %rcx
        addq    $8, %r9
        subq    $1, %rbx
        jnz     .Lrow

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r13
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
