.text
.globl trmm
.type trmm, @function
.cfi_startproc
trmm:
    /* Save callee-saved registers */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    /* Arguments:
       rdi = m (long)
       rsi = n (long)
       xmm0 = alpha (double)
       rdx = A (const double*)
       rcx = B (double*)
    */
    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */

    /* Broadcast alpha to xmm1 (two copies) */
    movsd   %xmm0, %xmm1
    unpcklpd %xmm1, %xmm1       /* xmm1 = [alpha, alpha] */

    /* Precompute strides: m*8 and n*8 */
    imulq   $8, %r12, %r10      /* r10 = m*8 */
    imulq   $8, %r13, %r11      /* r11 = n*8 */

    /* n2 = largest multiple of 2 <= n */
    movq    %r13, %rsi
    andq    $-2, %rsi           /* rsi = n2 */

    xorq    %r14, %r14          /* i = 0 */

i_loop:
    cmpq    %r12, %r14
    jge     end_i

    /* B_row_i = B + i * n8 */
    movq    %rcx, %r8
    imulq   %r11, %r14, %rax
    addq    %rax, %r8

    /* A_col_i = A + i*8 */
    movq    %rdx, %r9
    imulq   $8, %r14, %rax
    addq    %rax, %r9

    /* Vectorized loop over columns (chunks of 2) */
    xorq    %rbx, %rbx          /* j = 0 */

j_loop_vec:
    cmpq    %rsi, %rbx
    jge     j_loop_vec_end

    /* Load B[i][j], B[i][j+1] */
    movupd  (%r8,%rbx,8), %xmm5

    /* Initialize k = i+1 */
    leaq    1(%r14), %r15

    /* A_ptr = A_col_i + k * m8 */
    movq    %r15, %rax
    imulq   %r10, %rax
    addq    %r9, %rax

    /* B_row_k_ptr = B + k * n8 */
    movq    %r15, %rdi
    imulq   %r11, %rdi
    addq    %rcx, %rdi

k_loop:
    cmpq    %r12, %r15
    jge     k_loop_end

    /* Load A[k][i] and broadcast to two doubles */
    movsd   (%rax), %xmm2
    unpcklpd %xmm2, %xmm2       /* xmm2 = [A[k][i], A[k][i]] */

    /* Load B[k][j], B[k][j+1] */
    movupd  (%rdi,%rbx,8), %xmm3

    /* Multiply and accumulate: xmm5 += xmm2 * xmm3 */
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm5

    /* Next k */
    addq    %r10, %rax
    addq    %r11, %rdi
    incq    %r15
    jmp     k_loop

k_loop_end:
    /* Multiply by alpha */
    mulpd   %xmm1, %xmm5

    /* Store result */
    movupd  %xmm5, (%r8,%rbx,8)

    /* Next column chunk */
    addq    $2, %rbx
    jmp     j_loop_vec

j_loop_vec_end:
    /* Scalar remainder loop for last column if n is odd */
    cmpq    %r13, %rbx
    jge     end_j_scalar

j_loop_scalar:
    /* Load B[i][j] */
    movsd   (%r8,%rbx,8), %xmm5

    /* Initialize k = i+1 */
    leaq    1(%r14), %r15

    /* A_ptr = A_col_i + k * m8 */
    movq    %r15, %rax
    imulq   %r10, %rax
    addq    %r9, %rax

    /* B_row_k_ptr = B + k * n8 */
    movq    %r15, %rdi
    imulq   %r11, %rdi
    addq    %rcx, %rdi

k_loop_scalar:
    cmpq    %r12, %r15
    jge     k_loop_scalar_end

    /* Load A[k][i] */
    movsd   (%rax), %xmm2
    /* Load B[k][j] */
    movsd   (%rdi,%rbx,8), %xmm3

    /* Accumulate: xmm5 += xmm2 * xmm3 */
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm5

    /* Next k */
    addq    %r10, %rax
    addq    %r11, %rdi
    incq    %r15
    jmp     k_loop_scalar

k_loop_scalar_end:
    /* Multiply by alpha */
    mulsd   %xmm0, %xmm5

    /* Store result */
    movsd   %xmm5, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %r13, %rbx
    jl      j_loop_scalar

end_j_scalar:
    /* Next row i */
    incq    %r14
    jmp     i_loop

end_i:
    /* Restore callee-saved registers */
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size trmm, .-trmm
