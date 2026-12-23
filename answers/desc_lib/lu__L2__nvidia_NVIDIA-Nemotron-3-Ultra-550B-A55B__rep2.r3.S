.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl lu
.type lu, @function
.align 16
lu:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi = n, rsi = A, rdx = ipiv */
    movq    %rdi, %r12            /* r12 = n */
    movq    %rsi, %r13            /* r13 = A (base pointer) */
    movq    %rdx, %r14            /* r14 = ipiv */
    xorq    %r15, %r15            /* r15 = return value (0 = no zero pivot yet) */

    testq   %r12, %r12
    jle     .Lreturn              /* n <= 0 -> return 0 */

    /* row_stride = n * 8 (bytes per row) */
    movq    %r12, %r8
    salq    $3, %r8               /* %r8 = n * 8 */

    /* Load absolute value mask into %xmm15 */
    vmovapd abs_mask(%rip), %xmm15

    xorq    %rbx, %rbx            /* %rbx = k = 0 */

.Louter_loop:
    /* ---- Pivot search for column k ---- */
    /* max_idx = k, max_val = 0.0 */
    movq    %rbx, %rcx            /* %rcx = max_idx */
    vxorpd  %xmm0, %xmm0, %xmm0   /* %xmm0 = max_val = 0.0 */

    /* Compute address of A[k, k] = A + k*row_stride + k*8 */
    movq    %rbx, %r9
    imulq   %r8, %r9              /* %r9 = k * row_stride */
    leaq    (%r13,%rbx,8), %rdi   /* %rdi = A + k*8 */
    addq    %r9, %rdi             /* %rdi = &A[k, k] */

    movq    %rbx, %rsi            /* %rsi = i = k */

.Lpivot_loop:
    vmovsd  (%rdi), %xmm1         /* load A[i, k] */
    vandpd  %xmm15, %xmm1, %xmm2  /* |A[i, k]| */
    vcomisd %xmm2, %xmm0          /* compare with max_val */
    jbe     .Lpivot_next          /* if max_val >= current, keep old (tie -> smaller index) */
    vmovapd %xmm2, %xmm0          /* update max_val */
    movq    %rsi, %rcx            /* update max_idx */
.Lpivot_next:
    incq    %rsi
    addq    %r8, %rdi             /* next row: add row_stride */
    cmpq    %r12, %rsi
    jl      .Lpivot_loop

    /* Store pivot index in ipiv[k] */
    movq    %rcx, (%r14,%rbx,8)

    /* Check if pivot is zero */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1
    jne     .Lpivot_nonzero

    /* Zero pivot encountered */
    testq   %r15, %r15
    jnz     .Lnext_k              /* already recorded first zero pivot */
    leaq    1(%rbx), %r15         /* return value = k + 1 */
    jmp     .Lnext_k

.Lpivot_nonzero:
    /* Swap rows k and pivot_row (rcx) if different */
    cmpq    %rbx, %rcx
    je      .Lno_swap

    /* Row k base: A + k*row_stride */
    movq    %rbx, %rsi
    imulq   %r8, %rsi
    addq    %r13, %rsi            /* %rsi = row k base */

    /* Row pivot_row base: A + pivot_row*row_stride */
    movq    %rcx, %rdi
    imulq   %r8, %rdi
    addq    %r13, %rdi            /* %rdi = row pivot_row base */

    movq    %r12, %r9             /* %r9 = n (columns left) */

    /* Vectorized swap (2 doubles per iteration using XMM) */
    cmpq    $2, %r9
    jl      .Lswap_scalar
.Lswap_vec:
    vmovupd (%rsi), %xmm0
    vmovupd (%rdi), %xmm1
    vmovupd %xmm1, (%rsi)
    vmovupd %xmm0, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    subq    $2, %r9
    cmpq    $2, %r9
    jge     .Lswap_vec

.Lswap_scalar:
    testq   %r9, %r9
    jz      .Lswap_done
.Lswap_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vmovsd  %xmm1, (%rsi)
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r9
    jnz     .Lswap_scalar_loop
.Lswap_done:

.Lno_swap:
    /* Row k base is in %rsi (if swapped) or recompute */
    /* If we didn't swap, %rsi might not hold row k base. Recompute safely. */
    movq    %rbx, %rsi
    imulq   %r8, %rsi
    addq    %r13, %rsi            /* %rsi = row k base */

    /* Load pivot_val = A[k, k] */
    leaq    (%rsi,%rbx,8), %rax   /* %rax = &A[k,k] */
    vmovsd  (%rax), %xmm3         /* %xmm3 = pivot_val */

    /* ---- Compute multipliers: A[i, k] /= pivot_val for i = k+1 .. n-1 ---- */
    /* Start at row k+1, column k */
    leaq    %r8(%rsi), %rdi       /* %rdi = row (k+1) base */
    leaq    (%rdi,%rbx,8), %r9    /* %r9 = &A[k+1, k] */
    movq    %r12, %r10
    subq    %rbx, %r10
    decq    %r10                  /* %r10 = n - k - 1 */
    testq   %r10, %r10
    jle     .Lmultipliers_done
.Lmultipliers_loop:
    vmovsd  (%r9), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0   /* %xmm0 /= pivot_val */
    vmovsd  %xmm0, (%r9)
    addq    %r8, %r9              /* next row same column */
    decq    %r10
    jnz     .Lmultipliers_loop
.Lmultipliers_done:

    /* ---- Update trailing matrix: A[i, j] -= A[i, k] * A[k, j] ---- */
    /* %rsi = row k base, %rbx = k */
    /* Row k trailing part starts at column k+1 */
    /* We'll loop over rows i = k+1 .. n-1 */
    leaq    %r8(%rsi), %rdi       /* %rdi = row (k+1) base */
    movq    %r12, %r10
    subq    %rbx, %r10
    decq    %r10                  /* %r10 = number of rows to update */
    testq   %r10, %r10
    jle     .Ltrailing_done

.Ltrailing_outer:
    /* Row k trailing pointer (constant for all i) */
    leaq    8(%rsi,%rbx,8), %r11  /* %r11 = &A[k, k+1] */

    /* Multiplier for this row */
    leaq    (%rdi,%rbx,8), %rax   /* %rax = &A[i,k] */
    vmovsd  (%rax), %xmm4
    vunpcklpd %xmm4, %xmm4, %xmm4 /* broadcast multiplier to both lanes of xmm4 */

    /* Row i trailing pointer */
    leaq    8(%rdi,%rbx,8), %r9   /* %r9 = &A[i, k+1] */

    movq    %r12, %rcx
    subq    %rbx, %rcx
    decq    %rcx                  /* %rcx = n - k - 1 (columns to update) */

    cmpq    $2, %rcx
    jl      .Ltrailing_scalar

.Ltrailing_vec:
    vmovupd (%r9), %xmm0          /* load row i segment (2 doubles) */
    vmovupd (%r11), %xmm1         /* load row k segment (2 doubles) */
    vmulpd  %xmm4, %xmm1, %xmm1   /* row k * multiplier */
    vsubpd  %xmm1, %xmm0, %xmm0   /* row i - ... */
    vmovupd %xmm0, (%r9)          /* store */
    addq    $16, %r9
    addq    $16, %r11
    subq    $2, %rcx
    cmpq    $2, %rcx
    jge     .Ltrailing_vec

.Ltrailing_scalar:
    testq   %rcx, %rcx
    jz      .Ltrailing_row_done
.Ltrailing_scalar_loop:
    vmovsd  (%r9), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1   /* multiplier in low 64 bits of %xmm4 */
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $8, %r11
    decq    %rcx
    jnz     .Ltrailing_scalar_loop

.Ltrailing_row_done:
    /* Advance to next row */
    addq    %r8, %rdi
    decq    %r10
    jnz     .Ltrailing_outer

.Ltrailing_done:

.Lnext_k:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter_loop

.Lreturn:
    vzeroupper                    /* clean upper YMM state */
    movq    %r15, %rax            /* return value */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
