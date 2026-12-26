.globl trmm
.type trmm, @function
trmm:
    .cfi_startproc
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

    /* Arguments per System V AMD64 ABI:
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
    movq    %rdi, %rbx        /* rbx = m */
    movq    %rsi, %r12        /* r12 = n */
    vbroadcastsd %xmm0, %ymm0 /* ymm0 = alpha (4 copies) */
    movq    %rdx, %r13        /* r13 = A base */
    movq    %rcx, %r14        /* r14 = B base */

    /* Precompute strides */
    movq    %rbx, %r15
    shlq    $3, %r15          /* r15 = stride_A = m*8 */
    movq    %r12, %r10
    shlq    $3, %r10          /* r10 = stride_B = n*8 */

    /* Outer loop over i */
    xorq    %r9, %r9          /* r9 = i = 0 */

.outer_loop:
    cmpq    %r9, %rbx
    jge     .outer_done

    /* base_B_i = B + i*n*8 */
    movq    %r9, %rax
    imulq   %r12, %rax        /* rax = i*n */
    leaq    (%r14,%rax,8), %rdi   /* rdi = base_B_i */

    /* start_A_ptr = A + ((i+1)*m + i)*8 */
    movq    %r9, %rax
    incq    %rax              /* i+1 */
    imulq   %rbx, %rax        /* (i+1)*m */
    addq    %r9, %rax         /* (i+1)*m + i */
    leaq    (%r13,%rax,8), %rsi   /* rsi = start_A_ptr */

    /* k_count = m - i - 1 */
    movq    %rbx, %rcx
    subq    %r9, %rcx
    decq    %rcx              /* rcx = k_count */

    /* Column loop: vectorized part (j += 4) */
    xorq    %r11, %r11        /* r11 = j = 0 */

.vec_col_loop:
    leaq    4(%r11), %rax
    cmpq    %rax, %r12
    jl      .vec_col_done     /* if j+4 > n, exit vector loop */

    /* Load B[i][j..j+3] */
    vmovupd (%rdi,%r11,8), %ymm1

    /* k loop if needed */
    testq   %rcx, %rcx
    jle     .k_loop_done_vec

    /* Set up pointers for k loop */
    movq    %rsi, %rax                /* rax = A_ptr */
    movq    %r9, %rdx
    incq    %rdx
    imulq   %r12, %rdx                /* (i+1)*n */
    addq    %r11, %rdx                /* (i+1)*n + j */
    leaq    (%r14,%rdx,8), %r8        /* r8 = B_ptr */
    movq    %rcx, %rdx                /* rdx = counter */

.k_loop_vec:
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovupd (%r8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1   /* ymm1 += ymm2 * ymm3 */
    addq    %r15, %rax                /* A_ptr += stride_A */
    addq    %r10, %r8                 /* B_ptr += stride_B */
    decq    %rdx
    jnz     .k_loop_vec

.k_loop_done_vec:
    vmulpd  %ymm0, %ymm1, %ymm1       /* multiply by alpha */
    vmovupd %ymm1, (%rdi,%r11,8)      /* store B[i][j..j+3] */

    addq    $4, %r11
    jmp     .vec_col_loop

.vec_col_done:
    /* Scalar remainder loop */
.scalar_col_loop:
    cmpq    %r11, %r12
    jle     .col_done

    vmovsd  (%rdi,%r11,8), %xmm1      /* load B[i][j] */

    testq   %rcx, %rcx
    jle     .scalar_mul_alpha

    movq    %rsi, %rax                /* A_ptr */
    movq    %r9, %rdx
    incq    %rdx
    imulq   %r12, %rdx                /* (i+1)*n */
    addq    %r11, %rdx                /* (i+1)*n + j */
    leaq    (%r14,%rdx,8), %r8        /* B_ptr */
    movq    %rcx, %rdx                /* counter */

.scalar_k_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    %r15, %rax
    addq    %r10, %r8
    decq    %rdx
    jnz     .scalar_k_loop

.scalar_mul_alpha:
    vmulsd  %xmm0, %xmm1, %xmm1       /* multiply by alpha (low 64 bits) */
    vmovsd  %xmm1, (%rdi,%r11,8)      /* store B[i][j] */

    incq    %r11
    jmp     .scalar_col_loop

.col_done:
    incq    %r9
    jmp     .outer_loop

.outer_done:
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
