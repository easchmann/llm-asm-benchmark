.section .rodata.cst4,"aM",@progbits,4
.align 32
cst_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    .cfi_startproc
    /* Save callee-saved registers */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    pushq   %r12
    .cfi_def_cfa_offset 32
    pushq   %r13
    .cfi_def_cfa_offset 40
    pushq   %r14
    .cfi_def_cfa_offset 48
    pushq   %r15
    .cfi_def_cfa_offset 56

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */
    movq    %rsi, %rbx            /* rbx = n */
    movq    %rdx, %r12            /* r12 = src base (A) */
    movq    %rcx, %r13            /* r13 = dst base (B) */
    movq    %rdi, %r14            /* r14 = tsteps */
    shlq    $1, %r14              /* r14 = 2 * tsteps (total passes) */

    /* Precompute constants */
    movq    %rbx, %r15
    subq    $2, %r15              /* r15 = n-2 (interior size) */
    movq    %r15, %rbp
    shrq    $2, %rbp              /* rbp = vec_count = (n-2)/4 */
    shlq    $3, %rbx              /* rbx = stride = n*8 */

    /* Load constant 0.2 into ymm0 */
    vmovsd  cst_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.pass_loop:
    /* Initialize row pointers for i=1 */
    leaq    (%r12,%rbx), %r8      /* r8 = row_curr_src = src + stride */
    leaq    (%r13,%rbx), %r9      /* r9 = row_curr_dst = dst + stride */
    movq    %r12, %r10            /* r10 = row_up_src = src */
    leaq    (%r12,%rbx,2), %r11   /* r11 = row_down_src = src + 2*stride */

    /* Loop over rows i = 1 .. n-2 */
    movq    $1, %rsi              /* rsi = i */
.i_loop:
    /* Initialize column index for this row */
    movq    $1, %rdi              /* rdi = j (start at first interior column) */

    /* Vector loop over j */
    movq    %rbp, %rcx            /* rcx = vec_count */
    testq   %rcx, %rcx
    jz      .scalar_prep
.vec_loop:
    /* Load left, center, right, up, down */
    vmovupd (%r8,%rdi,8), %ymm1   /* center (j)     */
    vmovupd -8(%r8,%rdi,8), %ymm2 /* left   (j-1)   */
    vmovupd 8(%r8,%rdi,8), %ymm3  /* right  (j+1)   */
    vmovupd (%r10,%rdi,8), %ymm4  /* up             */
    vmovupd (%r11,%rdi,8), %ymm5  /* down           */

    /* Sum = center + left + right + up + down */
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* Multiply by 0.2 */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r9,%rdi,8)

    addq    $4, %rdi              /* j += 4 */
    decq    %rcx
    jnz     .vec_loop

.scalar_prep:
    /* Remaining scalar elements: count = (n-2) - 4*vec_count */
    movq    %rbp, %rcx
    shlq    $2, %rcx              /* rcx = 4*vec_count */
    movq    %r15, %rax
    subq    %rcx, %rax            /* rax = scalar_count */
    testq   %rax, %rax
    jz      .next_row
    movq    %rax, %rcx            /* rcx = scalar_count for loop */

.scalar_loop:
    /* Scalar version using xmm registers */
    vmovsd  -8(%r8,%rdi,8), %xmm1     /* left   */
    vaddsd  (%r8,%rdi,8), %xmm1, %xmm1 /* +center */
    vaddsd  8(%r8,%rdi,8), %xmm1, %xmm1 /* +right */
    vaddsd  (%r10,%rdi,8), %xmm1, %xmm1 /* +up    */
    vaddsd  (%r11,%rdi,8), %xmm1, %xmm1 /* +down  */
    vmulsd  %xmm0, %xmm1, %xmm1        /* *0.2   */
    vmovsd  %xmm1, (%r9,%rdi,8)        /* store  */

    incq    %rdi
    decq    %rcx
    jnz     .scalar_loop

.next_row:
    /* Update row pointers for next i */
    movq    %r8, %r10           /* up = current */
    movq    %r11, %r8           /* current = down */
    addq    %rbx, %r11          /* down += stride */
    addq    %rbx, %r9           /* dst row += stride */

    incq    %rsi                /* i++ */
    cmpq    %r15, %rsi
    jle     .i_loop

    /* Swap src and dst for next pass */
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13

    decq    %r14
    jnz     .pass_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .cfi_endproc
.size jacobi2d, .-jacobi2d
