/* call-id: 816747 */
    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)

   rdi = nrows
   rsi = ncols        (unused: column indices are assumed in range)
   rdx = rowptr
   rcx = col
   r8  = val
   r9  = x
   [rsp+8] = y

   Register plan inside the loops:
     r10 = y
     r11 = i (row index)
     rax = k   (current nonzero index, == rowptr[i] at row entry)
     rsi = end (rowptr[i+1])
     ymm0..ymm3 = vector accumulators
     xmm4 = scalar accumulator
*/

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    16(%rbp), %r10          /* r10 = y */

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r11, %r11              /* i = 0 */
    movq    (%rdx), %rax            /* k = rowptr[0] */

    .p2align 4
.Lrow_loop:
    movq    8(%rdx,%r11,8), %rsi    /* end = rowptr[i+1] */

    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator = 0 */

    movq    %rsi, %rbx
    subq    %rax, %rbx              /* nnz = end - k */
    jle     .Lrow_store             /* empty row (or malformed) -> store 0 */

    cmpq    $16, %rbx
    jl      .Ltail4_setup

    /* ---- 16-wide main body: 4 accumulators of 4 doubles ---- */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rsi, %r12
    subq    $15, %r12               /* loop while k <= end-16, i.e. k < end-15 */

    .p2align 4
.Lvec16_loop:
    /* --- block 0 --- */
    vpcmpeqd %xmm5, %xmm5, %xmm5            /* all-ones mask */
    vmovdqu (%rcx,%rax,8), %ymm6            /* col[k..k+3] (64-bit indices) */
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7  /* x[col[...]] */
    vmovupd (%r8,%rax,8), %ymm8             /* val[k..k+3] */
    vfmadd231pd %ymm7, %ymm8, %ymm0

    /* --- block 1 --- */
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vmovdqu 32(%rcx,%rax,8), %ymm6
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7
    vmovupd 32(%r8,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm8, %ymm1

    /* --- block 2 --- */
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vmovdqu 64(%rcx,%rax,8), %ymm6
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7
    vmovupd 64(%r8,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm8, %ymm2

    /* --- block 3 --- */
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vmovdqu 96(%rcx,%rax,8), %ymm6
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7
    vmovupd 96(%r8,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm8, %ymm3

    addq    $16, %rax
    cmpq    %r12, %rax
    jl      .Lvec16_loop

    /* combine the four accumulators into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    jmp     .Lvec4_check

.Ltail4_setup:
    vxorpd  %xmm0, %xmm0, %xmm0

.Lvec4_check:
    /* ---- 4-wide loop: while k <= end-4 ---- */
    movq    %rsi, %r12
    subq    $3, %r12                /* k < end-3  <=>  k+4 <= end */
    cmpq    %r12, %rax
    jge     .Lvec_reduce

    .p2align 4
.Lvec4_loop:
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vmovdqu (%rcx,%rax,8), %ymm6
    vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm7
    vmovupd (%r8,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm8, %ymm0

    addq    $4, %rax
    cmpq    %r12, %rax
    jl      .Lvec4_loop

.Lvec_reduce:
    /* horizontal sum of ymm0 into xmm4 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    /* ---- scalar remainder: k < end ---- */
    cmpq    %rsi, %rax
    jge     .Lrow_store

    .p2align 4
.Lscalar_loop:
    movq    (%rcx,%rax,8), %r13     /* j = col[k] */
    vmovsd  (%r9,%r13,8), %xmm0     /* x[j] */
    vmulsd  (%r8,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm4, (%r10,%r11,8)    /* y[i] = acc */

    movq    %rsi, %rax              /* next row starts where this one ended */
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
