.globl gemm
.text

gemm:
    pushq %rbx
    vzeroupper

    /* rbx = nj & -4 */
    movq %rsi, %rbx
    andq $-4, %rbx

    /* broadcast beta to ymm5 */
    vbroadcastsd %xmm1, %ymm5

    /* rows loop counter = ni */
    movq %rdi, %rdi

L_row_loop:
    /* scale C row by beta, vector part */
    xorq %rax, %rax          /* j = 0 */
    testq %rbx, %rbx
    jz L_scalar_scale

L_vec_scale:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl L_vec_scale

L_scalar_scale:
    cmpq %rsi, %rax
    jge L_k_loop_init

L_scl_scale:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_scl_scale

L_k_loop_init:
    xorq %r11, %r11          /* k = 0 */

L_k_loop:
    cmpq %rdx, %r11
    jge L_row_done

    /* load A[i][k] */
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* B row pointer r10 = B + k*nj*8 */
    movq %r9, %r10
    imulq %rsi, %r11
    leaq (%r10,%r11,8), %r10
    /* note: r11 is now k*nj, so restore k */
    xorq %r11, %r11

    /* vector part j=0..rbx-1 */
    xorq %rax, %rax

L_vec_mul:
    cmpq %rbx, %rax
    jge L_scalar_mul

    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    jmp L_vec_mul

L_scalar_mul:
    cmpq %rsi, %rax
    jge L_next_k

L_scl_mul:
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl L_scl_mul

L_next_k:
    incq %r11
    jmp L_k_loop

L_row_done:
    /* advance C row by nj*8, A row by nk*8 */
    imulq $8, %rsi, %rax
    addq %rax, %rcx
    imulq $8, %rdx, %rax
    addq %rax, %r8

    decq %rdi
    jnz L_row_loop

L_exit:
    vzeroupper
    popq %rbx
    ret
