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
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha (broadcast to 4 doubles) */

    /* Precompute strides: m*8 and n*8 */
    leaq    (%r12,%r12,3), %r10     /* r10 = m*8 */
    leaq    (%r13,%r13,3), %r11     /* r11 = n*8 */

    /* n4 = largest multiple of 4 <= n */
    movq    %r13, %rsi
    andq    $-4, %rsi               /* rsi = n4 */

    xorq    %r14, %r14              /* i = 0 */

i_loop:
    cmpq    %r12, %r14
    jge     end_i

    /* B_row_i = B + i * n8 */
    movq    %rcx, %r8
    imulq   %r11, %r14, %rax
    addq    %rax, %r8

    /* A_col_i = A + i*8 */
    movq    %rdx, %r9
    leaq    (%r14,%r14,1), %rax     /* i*2 */
    addq    %rax, %r9               /* actually i*8: leaq (%r14,%r14,3), %rax; addq %rax, %r9 */
    /* Correction: i*8 = i*2*4? Let's do leaq (%r14,%r14,3), %rax */
    leaq    (%r14,%r14,3), %rax
    addq    %rax, %r9

    /* Vectorized loop over columns (chunks of 4) */
    xorq    %rbx, %rbx              /* j = 0 */

j_loop_vec:
    cmpq    %rsi, %rbx
    jge     j_loop_vec_end

    /* Load B[i][j..j+3] */
    vmovupd (%r8,%rbx,8), %ymm1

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

    /* Load A[k][i] and broadcast */
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* Load B[k][j..j+3] */
    vmovupd (%rdi,%rbx,8), %ymm3

    /* Accumulate: ymm1 += ymm2 * ymm3 */
    vfmadd231pd %ymm2, %ymm3, %ymm1

    /* Next k */
    addq    %r10, %rax
    addq    %r11, %rdi
    incq    %r15
    jmp     k_loop

k_loop_end:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result */
    vmovupd %ymm1, (%r8,%rbx,8)

    /* Next column chunk */
    addq    $4, %rbx
    jmp     j_loop_vec

j_loop_vec_end:
    /* Scalar remainder loop for columns n4 .. n-1 */
    cmpq    %r13, %rbx
    jge     end_j_scalar

j_loop_scalar:
    /* Load B[i][j] */
    vmovsd  (%r8,%rbx,8), %xmm1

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
    vmovsd  (%rax), %xmm2
    /* Load B[k][j] */
    vmovsd  (%rdi,%rbx,8), %xmm3

    /* Accumulate: xmm1 += xmm2 * xmm3 */
    vfmadd231sd %xmm2, %xmm3, %xmm1

    /* Next k */
    addq    %r10, %rax
    addq    %r11, %rdi
    incq    %r15
    jmp     k_loop_scalar

k_loop_scalar_end:
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Store result */
    vmovsd  %xmm1, (%r8,%rbx,8)

    incq    %rbx
    cmpq    %r13, %rbx
    jl      j_loop_scalar

end_j_scalar:
    /* Next row i */
    incq    %r14
    jmp     i_loop

end_i:
    /* Clean up upper YMM state */
    vzeroupper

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
