.section .rodata
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # mask to clear sign bit for two doubles

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers:
    # rdi = n (long)
    # rsi = A (double*)
    # rdx = ipiv (long*)
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = A (base pointer)
    movq    %rdx, %r13        # r13 = ipiv
    xorq    %r14, %r14        # r14 = first_zero (0 = none yet)
    xorq    %r15, %r15        # r15 = k (column index)
    movq    %r12, %r8         # r8 = row_k_base = A + k*n*8 (starts at A)
    movq    %rbx, %rbp
    shlq    $3, %rbp          # rbp = n * 8 (byte stride between rows)

.outer_loop:
    cmpq    %rbx, %r15
    jge     .end_outer        # if k >= n, done

    # Precompute k*8 for column offset, keep in r9 for the whole iteration
    movq    %r15, %r9
    shlq    $3, %r9           # r9 = k * 8

    # ---------- Pivot search in column k, rows k..n-1 ----------
    movq    %r15, %r11        # r11 = p (pivot row), initially k

    # Load A[k*n + k] = *(row_k_base + k*8)
    vmovsd  (%r8,%r9), %xmm0
    vandpd  .Labs_mask(%rip), %xmm0, %xmm0   # xmm0 = |A[k][k]| (max_val)

    # If n == 1, skip the loop over i
    leaq    1(%r15), %rcx     # rcx = i = k+1
    cmpq    %rbx, %rcx
    jge     .pivot_search_done

    # row_i_base for i = k+1
    leaq    (%r8,%rbp), %r10  # r10 = row_i_base = A + (k+1)*n*8

.pivot_search_loop:
    # val = A[i*n + k] = *(row_i_base + k*8)
    vmovsd  (%r10,%r9), %xmm1
    vandpd  .Labs_mask(%rip), %xmm1, %xmm1   # xmm1 = |val|

    # Compare max_val (xmm0) with abs_val (xmm1): update if abs_val > max_val
    vcomisd %xmm0, %xmm1      # compare xmm1 (abs_val) and xmm0 (max_val)
    jbe     .not_greater      # if max_val >= abs_val, don't update (keep first on tie)

    # Update pivot
    vmovapd %xmm1, %xmm0      # max_val = abs_val (register-register move)
    movq    %rcx, %r11        # p = i

.not_greater:
    addq    $1, %rcx
    addq    %rbp, %r10        # next row_i_base
    cmpq    %rbx, %rcx
    jl      .pivot_search_loop

.pivot_search_done:
    # Check if max_val == 0
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jne     .pivot_nonzero

    # ---------- Zero pivot column ----------
    testq   %r14, %r14
    jnz     .store_piv_zero   # first_zero already set
    leaq    1(%r15), %r14     # first_zero = k+1

.store_piv_zero:
    movq    %r11, (%r13,%r15,8)   # ipiv[k] = p
    jmp     .next_k

.pivot_nonzero:
    # ---------- Non-zero pivot ----------
    movq    %r11, (%r13,%r15,8)   # ipiv[k] = p

    # Swap rows k and p if p != k
    cmpq    %r15, %r11
    je      .no_swap

    # Compute row_p_base = A + p * n * 8
    movq    %r11, %rax
    imulq   %rbp, %rax
    addq    %r12, %rax            # rax = row_p_base

    # Use rsi, rdi as temporary pointers for swapping
    movq    %r8, %rsi             # rsi = row_k_base
    movq    %rax, %rdi            # rdi = row_p_base

    # Vectorized swap: 4 doubles (32 bytes) per iteration
    movq    %rbx, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    testq   %rcx, %rcx
    jz      .swap_remainder

.swap_vec_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .swap_vec_loop

.swap_remainder:
    movq    %rbx, %rcx
    andq    $3, %rcx              # rcx = n % 4
    testq   %rcx, %rcx
    jz      .no_swap

.swap_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vmovsd  %xmm0, (%rdi)
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .swap_scalar_loop

.no_swap:
    # ---------- Divide column k below diagonal by pivot ----------
    # pivot = A[k*n + k] (now at diagonal after possible swap)
    vmovsd  (%r8,%r9), %xmm2     # xmm2 = pivot (using saved k8 in r9)

    # Loop i = k+1 .. n-1
    leaq    1(%r15), %rcx         # rcx = i
    cmpq    %rbx, %rcx
    jge     .next_k               # no rows below

    leaq    (%r8,%rbp), %r10      # r10 = row_i_base for i=k+1

.update_rows_loop:
    # factor = A[i*n + k] / pivot
    vmovsd  (%r10,%r9), %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3   # xmm3 = factor
    # Store factor back to L position
    vmovsd  %xmm3, (%r10,%r9)

    # Update row i for columns j = k+1 .. n-1
    leaq    1(%r15), %rdx         # rdx = j_start = k+1
    cmpq    %rbx, %rdx
    jge     .next_i               # no columns to update

    # Broadcast factor to ymm register
    vbroadcastsd %xmm3, %ymm3

    # Pointers to row k and row i starting at column j_start
    leaq    (%r8,%rdx,8), %rsi    # rsi = &A[k][j_start]
    leaq    (%r10,%rdx,8), %rdi   # rdi = &A[i][j_start]

    # Number of elements to update
    movq    %rbx, %rax
    subq    %rdx, %rax            # rax = n - (k+1)

    # Vectorized update: 4 doubles per iteration
    movq    %rax, %rdx
    shrq    $2, %rdx              # rdx = count / 4
    testq   %rdx, %rdx
    jz      .vec_update_remainder

.vec_update_loop:
    vmovupd (%rsi), %ymm0         # load 4 elements of row k
    vmovupd (%rdi), %ymm1         # load 4 elements of row i
    vmulpd  %ymm3, %ymm0, %ymm0   # factor * row_k
    vsubpd  %ymm0, %ymm1, %ymm1   # row_i - factor*row_k
    vmovupd %ymm1, (%rdi)         # store back to row i
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rdx
    jnz     .vec_update_loop

.vec_update_remainder:
    andq    $3, %rax              # rax = remaining elements (0..3)
    testq   %rax, %rax
    jz      .next_i

.scalar_update_loop:
    vmovsd  (%rsi), %xmm0         # load A[k][j]
    vmulsd  %xmm3, %xmm0, %xmm0   # factor * A[k][j]
    vmovsd  (%rdi), %xmm1         # load A[i][j]
    vsubsd  %xmm0, %xmm1, %xmm1   # A[i][j] - factor*A[k][j]
    vmovsd  %xmm1, (%rdi)         # store back
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .scalar_update_loop

.next_i:
    addq    $1, %rcx
    addq    %rbp, %r10            # next row_i_base
    cmpq    %rbx, %rcx
    jl      .update_rows_loop

.next_k:
    addq    %rbp, %r8             # row_k_base += n*8
    addq    $1, %r15
    jmp     .outer_loop

.end_outer:
    movq    %r14, %rax            # return first_zero (0 if none)
    vzeroupper                    # clean up AVX state

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
