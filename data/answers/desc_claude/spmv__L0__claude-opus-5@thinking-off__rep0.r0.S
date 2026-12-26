    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr,
             const long *col, const double *val,
             const double *x, double *y)
   rdi = nrows
   rsi = ncols
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   8(%rsp) = y
*/

spmv:
    testq   %rdi, %rdi
    jle     .Ldone_ret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* y pointer: after 6 pushes, original 8(%rsp) is now 56(%rsp) */
    movq    56(%rsp), %r10          /* r10 = y */

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rbx            /* k = rowptr[0] */

.Lrow_loop:
    movq    8(%rdx,%r11,8), %rbp    /* end = rowptr[i+1] */
    movq    %rbx, %rax              /* k = start */

    /* s = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rbp, %r12
    subq    %rax, %r12              /* n = end - start */
    jle     .Lrow_store_zero

    /* ---- 16-wide unrolled loop (4 ymm accumulators) ---- */
    cmpq    $16, %r12
    jl      .Ltail4_check

    movq    %r12, %r13
    andq    $-16, %r13
    addq    %rax, %r13              /* limit16 */

.Lloop16:
    /* block 0: k .. k+3 */
    movq    (%rcx,%rax,8), %r14
    movq    8(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm4
    vmovhpd (%r9,%r15,8), %xmm4, %xmm4
    movq    16(%rcx,%rax,8), %r14
    movq    24(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm5
    vmovhpd (%r9,%r15,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* block 1: k+4 .. k+7 */
    movq    32(%rcx,%rax,8), %r14
    movq    40(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm5
    vmovhpd (%r9,%r15,8), %xmm5, %xmm5
    movq    48(%rcx,%rax,8), %r14
    movq    56(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm6
    vmovhpd (%r9,%r15,8), %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm5, %ymm5
    vmulpd  32(%r8,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    /* block 2: k+8 .. k+11 */
    movq    64(%rcx,%rax,8), %r14
    movq    72(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm6
    vmovhpd (%r9,%r15,8), %xmm6, %xmm6
    movq    80(%rcx,%rax,8), %r14
    movq    88(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm7
    vmovhpd (%r9,%r15,8), %xmm7, %xmm7
    vinsertf128 $1, %xmm7, %ymm6, %ymm6
    vmulpd  64(%r8,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    /* block 3: k+12 .. k+15 */
    movq    96(%rcx,%rax,8), %r14
    movq    104(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm7
    vmovhpd (%r9,%r15,8), %xmm7, %xmm7
    movq    112(%rcx,%rax,8), %r14
    movq    120(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm8
    vmovhpd (%r9,%r15,8), %xmm8, %xmm8
    vinsertf128 $1, %xmm8, %ymm7, %ymm7
    vmulpd  96(%r8,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %r13, %rax
    jl      .Lloop16

.Ltail4_check:
    /* combine ymm1..3 into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* remaining count */
    movq    %rbp, %r12
    subq    %rax, %r12
    cmpq    $4, %r12
    jl      .Lhoriz

    movq    %r12, %r13
    andq    $-4, %r13
    addq    %rax, %r13

.Lloop4:
    movq    (%rcx,%rax,8), %r14
    movq    8(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm4
    vmovhpd (%r9,%r15,8), %xmm4, %xmm4
    movq    16(%rcx,%rax,8), %r14
    movq    24(%rcx,%rax,8), %r15
    vmovsd  (%r9,%r14,8), %xmm5
    vmovhpd (%r9,%r15,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vmulpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .Lloop4

.Lhoriz:
    /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail */
    cmpq    %rbp, %rax
    jge     .Lrow_store

.Lloop1:
    movq    (%rcx,%rax,8), %r14
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%r9,%r14,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbp, %rax
    jl      .Lloop1

.Lrow_store:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rbp, %rbx              /* next row start = end */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop
    jmp     .Lepilogue

.Lrow_store_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %rbp, %rbx
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone_ret:
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
