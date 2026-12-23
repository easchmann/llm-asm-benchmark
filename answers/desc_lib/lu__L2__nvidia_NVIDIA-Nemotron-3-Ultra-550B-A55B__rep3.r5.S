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

    /* row_stride = n * 8 (bytes per row) -> save in r14 (callee-saved) */
    movq    %rbx, %r14
    salq    $3, %r14          /* r14 = row_stride */

    /* Return value (first zero pivot index + 1, or 0) in r15 */
    xorq    %r15, %r15

    /* Constant for absolute value: clear sign bit (broadcast to both lanes of xmm14) */
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm14
    vpunpcklqdq %xmm14, %xmm14, %xmm14   /* duplicate to both 64-bit lanes */

    /* k = 0 */
    xorq    %r10, %r10        /* r10 = k */

.L_k_loop:
    cmpq    %r10, %rbx
    jle     .L_end            /* if k >= n, exit */

    /* col_offset = k * 8 */
    movq    %r10, %rcx
    salq    $3, %rcx          /* rcx = col_offset */

    /* ---------------------------------------------------------
       Pivot search in column k, rows k..n-1
       --------------------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0   /* max_val = 0.0 */
    movq    %r10, %rsi            /* max_idx = k */

    /* Initial pointer for i = k: A + k*row_stride + col_offset */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    addq    %rcx, %rax
    movq    %rax, %rdi            /* rdi = current element pointer */

    movq    %r10, %rax            /* i = k */
.L_pivot_loop:
    cmpq    %rax, %rbx
    jle     .L_pivot_done         /* if i >= n, done */

    vmovsd  (%rdi), %xmm1         /* load A[i*n + k] */
    vandpd  %xmm14, %xmm1, %xmm1  /* absolute value (clear sign bit) */
    vucomisd %xmm0, %xmm1         /* compare max_val (xmm0) with new value (xmm1) */
    jb      .L_update_max         /* if max_val < new_val (CF=1), update */
    /* if equal or greater, keep current max (smallest index) */

.L_pivot_next:
    incq    %rax                  /* i++ */
    addq    %r14, %rdi            /* advance pointer by row_stride */
    jmp     .L_pivot_loop

.L_update_max:
    vmovapd %xmm1, %xmm0          /* max_val = new value */
    movq    %rax, %rsi            /* max_idx = i */
    jmp     .L_pivot_next

.L_pivot_done:
    /* Store ipiv[k] = max_idx */
    movq    %rsi, (%r13, %r10, 8)

    /* Check if max_val == 0 */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0         /* compare max_val with 0 */
    je      .L_zero_pivot         /* if zero pivot */

.L_not_zero_pivot:
    /* ---------------------------------------------------------
       Swap rows k and p (rsi) for all columns 0..n-1
       --------------------------------------------------------- */
    /* row_k_ptr = A + k*row_stride */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    movq    %rax, %rdi            /* rdi = row_k_ptr */

    /* row_p_ptr = A + p*row_stride */
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    movq    %rax, %rsi            /* rsi = row_p_ptr */

    xorq    %rax, %rax            /* j = 0 */
.L_swap_loop:
    cmpq    %rbx, %rax
    jge     .L_swap_done          /* if j >= n, done */

    leaq    4(%rax), %rdx
    cmpq    %rdx, %rbx
    jl      .L_swap_remainder     /* if less than 4 elements left */

    vmovupd (%rdi, %rax, 8), %ymm0
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd %ymm1, (%rdi, %rax, 8)
    vmovupd %ymm0, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .L_swap_loop

.L_swap_remainder:
    cmpq    %rbx, %rax
    jge     .L_swap_done
    vmovsd  (%rdi, %rax, 8), %xmm0
    vmovsd  (%rsi, %rax, 8), %xmm1
    vmovsd  %xmm1, (%rdi, %rax, 8)
    vmovsd  %xmm0, (%rsi, %rax, 8)
    incq    %rax
    jmp     .L_swap_remainder

.L_swap_done:
    /* row_k_ptr is back in rdi */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    movq    %rax, %rdi            /* rdi = row_k_ptr */

    /* ---------------------------------------------------------
       Division: A[i*n + k] /= pivot for i = k+1..n-1
       --------------------------------------------------------- */
    /* pivot = A[k*n + k] = *(row_k_ptr + col_offset) */
    vmovsd  (%rdi, %rcx), %xmm0   /* load pivot */

    /* i = k+1, row_i_ptr = row_k_ptr + row_stride */
    movq    %r10, %rax
    incq    %rax                  /* i = k+1 */
    leaq    (%rdi, %r14), %rsi    /* rsi = row_{k+1}_ptr (start of row) */
.L_div_loop:
    cmpq    %rax, %rbx
    jle     .L_div_done
    vmovsd  (%rsi, %rcx), %xmm1   /* load A[i*n + k] */
    vdivsd  %xmm0, %xmm1, %xmm1   /* divide by pivot */
    vmovsd  %xmm1, (%rsi, %rcx)   /* store back */
    incq    %rax
    addq    %r14, %rsi            /* next row */
    jmp     .L_div_loop

.L_div_done:

    /* ---------------------------------------------------------
       Rank-1 update: A[i*n + j] -= A[i*n + k] * A[k*n + j]
       for i = k+1..n-1, j = k+1..n-1
       --------------------------------------------------------- */
    /* row_k_vector_start = A + k*row_stride + col_offset + 8 (column k+1) */
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    addq    %rcx, %rax
    addq    $8, %rax
    movq    %rax, %rdi            /* rdi = row_k_vector_start */

    /* row_k_vector_end = A + (k+1)*row_stride (end of row k) */
    movq    %r10, %rax
    incq    %rax
    imulq   %r14, %rax
    addq    %r12, %rax
    movq    %rax, %rdx            /* rdx = row_k_vector_end */

    /* i = k+1, pointer to A[i*n + k] (column k) */
    movq    %r10, %rax
    incq    %rax                  /* i = k+1 */
    imulq   %r14, %rax
    addq    %r12, %rax
    addq    %rcx, %rax            /* rax = A + i*row_stride + col_offset */
    movq    %rax, %rsi            /* rsi = pointer to A[i*n + k] for i=k+1 */

    /* Outer loop over i: use r11 for row index i */
    movq    %r10, %r11
    incq    %r11                  /* r11 = i = k+1 */
.L_update_i_loop:
    cmpq    %r11, %rbx
    jle     .L_update_done

    /* Load aik = A[i*n + k] from rsi */
    vmovsd  (%rsi), %xmm0
    /* Duplicate aik to both lanes of xmm0 for 2-element vector */
    vunpcklpd %xmm0, %xmm0, %xmm0

    /* Inner loop over j */
    movq    %rdi, %rcx            /* rcx = row_k_ptr (column k+1) */
    leaq    8(%rsi), %r8          /* r8 = row_i_ptr (column k+1) */

.L_update_j_loop:
    cmpq    %rcx, %rdx
    jle     .L_update_j_done      /* if rcx >= end, done */

    leaq    16(%rcx), %r9
    cmpq    %r9, %rdx
    jl      .L_update_j_remainder /* if less than 2 elements left */

    vmovupd (%rcx), %xmm1         /* load 2 doubles from row k */
    vmovupd (%r8), %xmm2          /* load 2 doubles from row i */
    vmulpd  %xmm0, %xmm1, %xmm1   /* xmm1 = aik * row_k_chunk */
    vsubpd  %xmm1, %xmm2, %xmm2   /* xmm2 = row_i_chunk - xmm1 */
    vmovupd %xmm2, (%r8)
    addq    $16, %rcx
    addq    $16, %r8
    jmp     .L_update_j_loop

.L_update_j_remainder:
    cmpq    %rcx, %rdx
    jle     .L_update_j_done
    vmovsd  (%rcx), %xmm1
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    jmp     .L_update_j_remainder

.L_update_j_done:
    /* Next i */
    incq    %r11
    addq    %r14, %rsi            /* rsi += row_stride (next row's column k) */
    jmp     .L_update_i_loop

.L_update_done:
    jmp     .L_next_k

.L_zero_pivot:
    /* First zero pivot? Record k+1 if not already recorded. */
    testq   %r15, %r15
    jnz     .L_next_k
    leaq    1(%r10), %r15         /* return value = k+1 */

.L_next_k:
    incq    %r10
    jmp     .L_k_loop

.L_end:
    /* Return value in rax */
    movq    %r15, %rax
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
