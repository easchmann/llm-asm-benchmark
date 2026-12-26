.section .text
.balign 32
.globl spmv
.type spmv, @function

spmv:
    /* System V AMD64 ABI arguments:
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+8] = y
     */

    /* Save callee-saved registers: rbx, rbp, r12-r15 */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* 6 pushes * 8 = 48 bytes. Return address at rsp+48.
     * 7th argument (y) at rsp+56. */
    movq    56(%rsp), %r15        /* y */

    movq    %rdi, %r14            /* nrows */
    movq    %rdx, %r12            /* rowptr */
    movq    %rcx, %rbx            /* col */
    movq    %r8,  %r10            /* val */
    movq    %r9,  %r11            /* x */

    testq   %r14, %r14
    jle     .L_done

    xorq    %rax, %rax            /* row index i = 0 */

.L_outer_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r12,%rax,8), %rdi   /* rowptr[i] */
    movq    8(%r12,%rax,8), %rsi  /* rowptr[i+1] */
    subq    %rdi, %rsi            /* rsi = row_len (number of nonzeros) */
    je      .L_row_empty          /* empty row */

    /* Initialize 4 partial sum accumulators */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    /* Base pointers for this row's data */
    leaq    (%r10,%rdi,8), %r8    /* val + rowptr[i] * 8 */
    leaq    (%rbx,%rdi,8), %rcx   /* col + rowptr[i] * 8 */

    cmpq    $4, %rsi
    jl      .L_scalar_loop

.L_vec_loop:
    /* Load 4 column indices */
    movq    (%rcx), %rdi
    movq    8(%rcx), %rbp
    movq    16(%rcx), %r13
    movq    24(%rcx), %r14

    /* Load 4 matrix values (scalar doubles) */
    vmovsd  (%r8), %xmm4
    vmovsd  8(%r8), %xmm5
    vmovsd  16(%r8), %xmm6
    vmovsd  24(%r8), %xmm7

    /* Load 4 elements of x vector (gather via scalar loads) */
    vmovsd  (%r11,%rdi,8), %xmm8
    vmovsd  (%r11,%rbp,8), %xmm9
    vmovsd  (%r11,%r13,8), %xmm10
    vmovsd  (%r11,%r14,8), %xmm11

    /* Fused multiply-add: sum += val * x */
    vfmadd231sd %xmm4, %xmm8, %xmm0
    vfmadd231sd %xmm5, %xmm9, %xmm1
    vfmadd231sd %xmm6, %xmm10, %xmm2
    vfmadd231sd %xmm7, %xmm11, %xmm3

    /* Advance pointers by 4 elements (32 bytes) */
    addq    $32, %r8
    addq    $32, %rcx
    subq    $4, %rsi
    jge     .L_vec_loop

.L_scalar_loop:
    testq   %rsi, %rsi
    jz      .L_reduce_sums
    vmovsd  (%r8), %xmm4
    movq    (%rcx), %rdi
    vmovsd  (%r11,%rdi,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rsi
    jne     .L_scalar_loop

.L_reduce_sums:
    /* Horizontal reduction of 4 partial sums */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)  /* y[i] = sum */

    jmp     .L_next_row

.L_row_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)

.L_next_row:
    incq    %rax
    cmpq    %r14, %rax
    jne     .L_outer_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
