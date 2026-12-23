.section .text
.globl trmm
.type trmm, @function
.align 16
trmm:
    /* Prologue: save callee-saved registers and align stack to 16 bytes */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* 16-byte stack alignment */

    /* Arguments (System V AMD64 ABI):
       rdi = m
       rsi = n
       xmm0 = alpha
       rcx = A
       r8  = B
    */
    movq    %rdi, %rbx          /* rbx = m */
    movq    %rsi, %r12          /* r12 = n */
    movq    %rcx, %r13          /* r13 = A base address */
    movq    %r8,  %r14          /* r14 = B base address */

    /* Compute strides in bytes: stride_A = m*8, stride_B = n*8 */
    movq    %rbx, %r15
    salq    $3, %r15            /* r15 = stride_A */
    movq    %r12, %rbp
    salq    $3, %rbp            /* rbp = stride_B */

    /* Broadcast alpha to ymm0 (4 doubles) */
    vbroadcastsd %xmm0, %ymm0

    /* Initialize pointers for i = 0 */
    movq    %r13, %rsi          /* rsi = base_A_col_i = A (column 0) */
    movq    %r14, %rdi          /* rdi = base_B_row_i = B (row 0) */
    leaq    (%r13, %r15), %r10  /* r10 = ptr_A_start = A + stride_A (k = i+1 = 1) */
    leaq    (%r14, %rbp), %r11  /* r11 = ptr_B_start = B + stride_B (k = 1) */
    xorq    %r8, %r8            /* r8 = i = 0 */

.L_outer_loop:
    cmpq    %r8, %rbx
    jge     .L_outer_done       /* if i >= m, done */

    xorq    %r9, %r9            /* r9 = j = 0 (reset for each i) */

    /* Vectorized loop over j (step 4) */
.L_vector_loop:
    /* Check if at least 4 columns remain: n - j >= 4 */
    movq    %r12, %rax
    subq    %r9, %rax           /* rax = n - j */
    cmpq    $4, %rax
    jl      .L_vector_done      /* if remaining < 4, exit vector loop */

    /* Load B[i*n + j .. j+3] into ymm1 */
    vmovupd (%rdi, %r9, 8), %ymm1

    /* Setup k loop: k_count = m - i - 1 */
    movq    %rbx, %rcx
    subq    %r8, %rcx
    subq    $1, %rcx            /* rcx = m - i - 1 */
    jle     .L_k_loop_done_vec  /* if k_count <= 0, skip k loop */

    /* Initialize ptr_A and ptr_B for this (i, j) */
    movq    %r10, %rdx          /* rdx = ptr_A = ptr_A_start */
    movq    %r11, %rax          /* rax = ptr_B = ptr_B_start */

.L_k_loop_vec:
    /* Load A[k*m + i] and broadcast to ymm2 */
    vbroadcastsd (%rdx), %ymm2
    /* Load B[k*n + j .. j+3] into ymm3 */
    vmovupd (%rax, %r9, 8), %ymm3
    /* FMA: ymm1 += ymm2 * ymm3 */
    vfmadd132pd %ymm2, %ymm3, %ymm1

    addq    %r15, %rdx          /* ptr_A += stride_A */
    addq    %rbp, %rax          /* ptr_B += stride_B */
    decq    %rcx
    jne     .L_k_loop_vec

.L_k_loop_done_vec:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Store result back to B[i*n + j .. j+3] */
    vmovupd %ymm1, (%rdi, %r9, 8)

    /* Next j */
    addq    $4, %r9
    jmp     .L_vector_loop

.L_vector_done:
    /* Scalar remainder loop for j from r9 to n-1 */
    cmpq    %r9, %r12
    jge     .L_scalar_done      /* if j >= n, done */

.L_scalar_loop:
    /* Load scalar B[i*n + j] */
    movsd   (%rdi, %r9, 8), %xmm1

    /* Scalar k loop */
    movq    %rbx, %rcx
    subq    %r8, %rcx
    subq    $1, %rcx
    jle     .L_scalar_k_done

    movq    %r10, %rdx
    movq    %r11, %rax

.L_scalar_k_loop:
    movsd   (%rdx), %xmm2       /* A_val */
    movsd   (%rax, %r9, 8), %xmm3 /* B_val */
    mulsd   %xmm3, %xmm2        /* A_val * B_val */
    addsd   %xmm2, %xmm1        /* accumulate */

    addq    %r15, %rdx
    addq    %rbp, %rax
    decq    %rcx
    jne     .L_scalar_k_loop

.L_scalar_k_done:
    mulsd   %xmm0, %xmm1        /* multiply by alpha */
    movsd   %xmm1, (%rdi, %r9, 8)

    incq    %r9
    cmpq    %r9, %r12
    jl      .L_scalar_loop

.L_scalar_done:
    /* Update pointers for next i */
    incq    %r8                 /* i++ */
    addq    %rbp, %rdi          /* base_B_row_i += stride_B */
    addq    $8, %rsi            /* base_A_col_i += 8 */
    addq    %r15, %r10          /* ptr_A_start += stride_A */
    addq    $8, %r10            /* ptr_A_start += 8 */
    addq    %rbp, %r11          /* ptr_B_start += stride_B */

    jmp     .L_outer_loop

.L_outer_done:
    /* Epilogue: restore registers and return */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
