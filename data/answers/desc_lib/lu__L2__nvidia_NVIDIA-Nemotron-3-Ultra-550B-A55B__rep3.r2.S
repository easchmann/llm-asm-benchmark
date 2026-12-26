.section .text
.globl lu
.type lu, @function
lu:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n (long)
       rsi = A (double*)
       rdx = ipiv (long*) */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = A */
    movq    %rdx, %r13        /* r13 = ipiv */

    /* row_stride = n * 8 (bytes per row) */
    movq    %rbx, %r8
    salq    $3, %r8           /* r8 = row_stride */

    /* Return value (first zero pivot index + 1, or 0) in rdx */
    xorq    %rdx, %rdx

    /* Constant for absolute value: clear sign bit */
    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm15      /* xmm15 = abs mask */

    /* k = 0 */
    xorq    %r14, %r14

.L_k_loop:
    cmpq    %r14, %rbx
    jge     .L_end            /* if k >= n, exit */

    /* col_offset = k * 8 */
    movq    %r14, %r9
    salq    $3, %r9           /* r9 = col_offset */

    /* ---------------------------------------------------------
       Pivot search in column k, rows k..n-1
       --------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0   /* max_val = 0.0 */
    movq    %r14, %r15            /* max_idx = k */

    /* Initial pointer for i = k: A + k*row_stride + col_offset */
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    addq    %r9, %rax
    movq    %rax, %r10            /* r10 = current element pointer */

    movq    %r14, %rax            /* i = k */
.L_pivot_loop:
    cmpq    %rax, %rbx
    jle     .L_pivot_done         /* if i >= n, done */

    vmovsd  (%r10), %xmm1         /* load A[i*n + k] */
    vandpd  %xmm15, %xmm1, %xmm1  /* absolute value (clear sign bit) */
    vucomisd %xmm0, %xmm1         /* compare max_val (xmm0) with new value (xmm1) */
    ja      .L_update_max         /* if new > max_val, update */
    /* if equal or less, keep current max (smallest index) */

.L_pivot_next:
    incq    %rax                  /* i++ */
    addq    %r8, %r10             /* advance pointer by row_stride */
    jmp     .L_pivot_loop

.L_update_max:
    vmovapd %xmm1, %xmm0          /* max_val = new value */
    movq    %rax, %r15            /* max_idx = i */
    jmp     .L_pivot_next

.L_pivot_done:
    /* Store ipiv[k] = max_idx */
    movq    %r15, (%r13, %r14, 8)

    /* Check if max_val == 0 */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0         /* compare max_val with 0 */
    je      .L_zero_pivot         /* if zero pivot */

.L_not_zero_pivot:
    /* ---------------------------------------------------------
       Swap rows k and p (r15) for all columns 0..n-1
       --------------------------------------------------------- */
    /* row_k_ptr = A + k*row_stride */
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movq    %rax, %r10            /* r10 = row_k_ptr */

    /* row_p_ptr = A + p*row_stride */
    movq    %r15, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movq    %rax, %r11            /* r11 = row_p_ptr */

    xorq    %rcx, %rcx            /* j = 0 */
.L_swap_loop:
    cmpq    %rcx, %rbx
    jle     .L_swap_done          /* if j >= n, done */

    leaq    4(%rcx), %rax
    cmpq    %rax, %rbx
    jl      .L_swap_remainder     /* if less than 4 elements left */

    vmovupd (%r10, %rcx, 8), %ymm0
    vmovupd (%r11, %rcx, 8), %ymm1
    vmovupd %ymm1, (%r10, %rcx, 8)
    vmovupd %ymm0, (%r11, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_swap_loop

.L_swap_remainder:
    cmpq    %rcx, %rbx
    jge     .L_swap_done
    vmovsd  (%r10, %rcx, 8), %xmm0
    vmovsd  (%r11, %rcx, 8), %xmm1
    vmovsd  %xmm1, (%r10, %rcx, 8)
    vmovsd  %xmm0, (%r11, %rcx, 8)
    incq    %rcx
    jmp     .L_swap_remainder

.L_swap_done:

    /* ---------------------------------------------------------
       Division: A[i*n + k] /= pivot for i = k+1..n-1
       --------------------------------------------------------- */
    /* pivot = A[k*n + k] = *(row_k_ptr + col_offset) */
    vmovsd  (%r10, %r9), %xmm0    /* load pivot */

    /* i = k+1, row_i_ptr = row_k_ptr + row_stride */
    movq    %r14, %rax
    incq    %rax                  /* i = k+1 */
    leaq    (%r10, %r8), %r10     /* r10 = row_{k+1}_ptr (start of row) */
.L_div_loop:
    cmpq    %rax, %rbx
    jle     .L_div_done
    vmovsd  (%r10, %r9), %xmm1    /* load A[i*n + k] */
    vdivsd  %xmm0, %xmm1, %xmm1   /* divide by pivot */
    vmovsd  %xmm1, (%r10, %r9)    /* store back */
    incq    %rax
    addq    %r8, %r10             /* next row */
    jmp     .L_div_loop

.L_div_done:

    /* ---------------------------------------------------------
       Rank-1 update: A[i*n + j] -= A[i*n + k] * A[k*n + j]
       for i = k+1..n-1, j = k+1..n-1
       --------------------------------------------------------- */
    /* row_k_vector_start = A + k*row_stride + col_offset + 8 (column k+1) */
    movq    %r14, %rcx
    imulq   %r8, %rcx
    addq    %r12, %rcx
    addq    %r9, %rcx
    addq    $8, %rcx
    movq    %rcx, %r10            /* r10 = row_k_vector_start */

    /* row_k_vector_end = A + (k+1)*row_stride (end of row k) */
    movq    %r14, %rax
    incq    %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movq    %rax, %r9             /* r9 = row_k_vector_end */

    /* i = k+1, pointer to A[i*n + k] (column k) */
    movq    %r14, %rax
    incq    %rax                  /* i = k+1 */
    imulq   %r8, %rax
    addq    %r12, %rax
    /* recompute col_offset = k*8 */
    movq    %r14, %rcx
    salq    $3, %rcx              /* rcx = col_offset */
    addq    %rcx, %rax            /* rax = A + i*row_stride + col_offset */
    movq    %rax, %r11            /* r11 = pointer to A[i*n + k] for i=k+1 */

    /* Outer loop over i */
    movq    %r14, %rax
    incq    %rax                  /* i = k+1 */
    /* r11 already points to A[(k+1)*n + k] */
    /* r10 = row_k_vector_start */
    /* r9 = row_k_vector_end */
    /* r8 = row_stride */
.L_update_i_loop:
    cmpq    %rax, %rbx
    jle     .L_update_done

    /* Load aik = A[i*n + k] from r11 */
    vmovsd  (%r11), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* broadcast aik to ymm0 */

    /* Inner loop over j */
    movq    %r10, %rsi            /* rsi = row_k_ptr (column k+1) */
    leaq    8(%r11), %rdi         /* rdi = row_i_ptr (column k+1) */

.L_update_j_loop:
    cmpq    %rsi, %r9
    jle     .L_update_j_done      /* if rsi >= end, done */

    leaq    32(%rsi), %rcx        /* rsi + 32 bytes (4 doubles) */
    cmpq    %rcx, %r9
    jl      .L_update_j_remainder /* if less than 4 elements left */

    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1   /* ymm1 = aik * row_k_chunk */
    vsubpd  %ymm1, %ymm2, %ymm2   /* ymm2 = row_i_chunk - ymm1 */
    vmovupd %ymm2, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    jmp     .L_update_j_loop

.L_update_j_remainder:
    cmpq    %rsi, %r9
    jle     .L_update_j_done
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    jmp     .L_update_j_remainder

.L_update_j_done:
    /* Next i */
    incq    %rax
    addq    %r8, %r11             /* r11 += row_stride (next row's column k) */
    jmp     .L_update_i_loop

.L_update_done:
    jmp     .L_next_k

.L_zero_pivot:
    /* First zero pivot? Record k+1 if not already recorded. */
    testq   %rdx, %rdx
    jnz     .L_next_k
    leaq    1(%r14), %rdx         /* return value = k+1 */

.L_next_k:
    incq    %r14
    jmp     .L_k_loop

.L_end:
    /* Return value in rax */
    movq    %rdx, %rax
    vzeroupper                    /* clean up AVX state */

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
