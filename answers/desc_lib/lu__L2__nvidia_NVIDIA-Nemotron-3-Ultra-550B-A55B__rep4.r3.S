.section .text
.globl lu
.type lu, @function
lu:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers:
       rdi = n (long)
       rsi = A (double*)
       rdx = ipiv (long*)
    */
    movq    %rdi, %r15        /* r15 = n */
    movq    %rsi, %r13        /* r13 = A_base */
    movq    %rdx, %r14        /* r14 = ipiv_base */

    /* Precompute n8 = n * 8 */
    movq    %r15, %r12
    shlq    $3, %r12          /* r12 = n8 */

    /* Initialize absolute value mask in xmm14: 0x7FFFFFFFFFFFFFFF in each 64-bit lane */
    vxorpd  %xmm14, %xmm14, %xmm14
    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm14
    vpunpcklqdq %xmm14, %xmm14, %xmm14   /* broadcast to both lanes */

    xorq    %rbx, %rbx        /* rbx = k = 0 */
    movq    $-1, %rbp         /* rbp = first_zero_pivot = -1 */

    movq    %r13, %rsi        /* rsi = row_k_base = A_base */
    movq    %r13, %rdi        /* rdi = col_k_base = A_base */

k_loop:
    cmpq    %r15, %rbx
    jge     end_k_loop

    /* ---------- Pivot search for column k ---------- */
    /* col_k_base = rdi = A_base + k*8
       Scan rows i = k .. n-1.
       Address of A[i,k] = col_k_base + i * n8.
       Start with i = k: ptr = col_k_base + k * n8.
    */
    movq    %rbx, %rax        /* rax = k */
    imulq   %r12, %rax        /* rax = k * n8 */
    addq    %rdi, %rax        /* rax = &A[k,k] */

    movq    %r15, %rcx        /* rcx = n */
    subq    %rbx, %rcx        /* rcx = n - k (loop count) */

    movq    %rbx, %r8         /* r8 = ipiv_k = k */
    movq    %rbx, %r9         /* r9 = current i = k */

    vxorpd  %xmm0, %xmm0, %xmm0   /* xmm0 = max_val = 0.0 */

pivot_search_loop:
    vmovsd  (%rax), %xmm1         /* load A[i,k] */
    vandpd  %xmm14, %xmm1, %xmm1  /* |A[i,k]| */
    vucomisd %xmm0, %xmm1         /* compare max_val (xmm0) with current (xmm1) */
    jbe     not_greater           /* if max_val >= current, skip */
    vmovapd %xmm1, %xmm0          /* update max_val */
    movq    %r9, %r8              /* update ipiv_k = i */
not_greater:
    addq    %r12, %rax            /* advance to next row (i+1) */
    incq    %r9                   /* i++ */
    decq    %rcx
    jnz     pivot_search_loop

    /* Store ipiv[k] = ipiv_k */
    movq    %rbx, %rax
    shlq    $3, %rax              /* k * 8 */
    movq    %r8, (%r14,%rax)      /* ipiv[k] = ipiv_k */

    /* Check if max_val == 0 */
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jne     pivot_nonzero

    /* ---------- Zero pivot ---------- */
    cmpq    $-1, %rbp
    jne     skip_record
    movq    %rbx, %rbp            /* record first zero pivot k */
skip_record:
    /* Advance to next column without elimination */
    addq    %r12, %rsi            /* row_k_base += n8 */
    addq    $8, %rdi              /* col_k_base += 8 */
    incq    %rbx
    jmp     k_loop

pivot_nonzero:
    /* ---------- Row interchange if needed ---------- */
    cmpq    %rbx, %r8
    je      no_swap

    /* Compute row_ipiv_base = A_base + ipiv_k * n8 */
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r13, %rax            /* rax = row_ipiv_base */

    /* Swap rows rsi (row_k_base) and rax (row_ipiv_base) for all n columns */
    movq    %rsi, %r9             /* r9 = row_k pointer */
    movq    %rax, %r10            /* r10 = row_ipiv pointer */
    movq    %r15, %rcx            /* rcx = n */
    movq    %rcx, %r11
    shrq    $2, %r11              /* r11 = n/4 (YMM chunks) */
    jz      swap_remainder

swap_chunks:
    vmovupd (%r9), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd %ymm1, (%r9)
    vmovupd %ymm0, (%r10)
    addq    $32, %r9
    addq    $32, %r10
    decq    %r11
    jnz     swap_chunks

swap_remainder:
    andq    $3, %rcx              /* rcx = n % 4 */
    jz      swap_done
    movq    %rcx, %r11
swap_scalar_loop:
    vmovsd  (%r9), %xmm0
    vmovsd  (%r10), %xmm1
    vmovsd  %xmm1, (%r9)
    vmovsd  %xmm0, (%r10)
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     swap_scalar_loop
swap_done:

no_swap:
    /* ---------- Elimination for rows i = k+1 .. n-1 ---------- */
    /* pivot_val = A[k,k] = [row_k_base + k*8] */
    vmovsd  (%rsi,%rbx,8), %xmm2  /* xmm2 = pivot_val */

    /* Number of rows to eliminate: n - k - 1 */
    movq    %r15, %rcx
    subq    %rbx, %rcx
    decq    %rcx
    jle     elimination_done

    /* row_i_ptr = A_base + (k+1)*n8 */
    leaq    1(%rbx), %r9          /* r9 = i = k+1 */
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r13, %rax            /* rax = row_i_ptr */

elimination_loop:
    /* multiplier = A[i,k] / pivot_val */
    vmovsd  (%rax,%rbx,8), %xmm3  /* load A[i,k] */
    vdivsd  %xmm2, %xmm3, %xmm3   /* xmm3 = multiplier */
    vmovsd  %xmm3, (%rax,%rbx,8)  /* store multiplier in L */

    /* Broadcast multiplier to YMM */
    vbroadcastsd %xmm3, %ymm3

    /* Pointers to start of update (column k+1) */
    leaq    8(%rax,%rbx,8), %r10  /* r10 = row_i_update_ptr */
    leaq    8(%rsi,%rbx,8), %r11  /* r11 = row_k_update_ptr */

    /* Number of elements to update: n - k - 1 */
    movq    %r15, %r8
    subq    %rbx, %r8
    decq    %r8                   /* r8 = count */
    movq    %r8, %rdx
    shrq    $2, %rdx              /* rdx = count/4 */
    jz      vec_update_remainder

vec_update_loop:
    vmovupd (%r11), %ymm0         /* load row_k segment */
    vmulpd  %ymm3, %ymm0, %ymm0   /* multiplier * row_k */
    vmovupd (%r10), %ymm1         /* load row_i segment */
    vsubpd  %ymm0, %ymm1, %ymm1   /* row_i - multiplier*row_k */
    vmovupd %ymm1, (%r10)         /* store back */
    addq    $32, %r10
    addq    $32, %r11
    decq    %rdx
    jnz     vec_update_loop

vec_update_remainder:
    andq    $3, %r8
    jz      row_done
    movq    %r8, %rdx
scalar_update_loop:
    vmovsd  (%r11), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%r10), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rdx
    jnz     scalar_update_loop

row_done:
    /* Next row */
    addq    %r12, %rax            /* row_i_ptr += n8 */
    incq    %r9
    decq    %rcx
    jnz     elimination_loop

elimination_done:
    /* Advance to next k */
    addq    %r12, %rsi            /* row_k_base += n8 */
    addq    $8, %rdi              /* col_k_base += 8 */
    incq    %rbx
    jmp     k_loop

end_k_loop:
    /* Return value: 0 if no zero pivot, else first_zero_pivot + 1 */
    cmpq    $-1, %rbp
    je      return_zero
    movq    %rbp, %rax
    incq    %rax
    jmp     return_ret
return_zero:
    xorq    %rax, %rax
return_ret:
    vzeroupper
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
