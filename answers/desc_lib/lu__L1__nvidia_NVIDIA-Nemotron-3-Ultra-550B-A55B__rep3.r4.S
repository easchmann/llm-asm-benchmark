.section .rodata
.align 32
.L_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # Mask to clear sign bit (absolute value for doubles)

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register Assignment (System V AMD64 ABI):
    # %rdi = n (input), %rsi = A (input/output), %rdx = ipiv (output)
    # Callee-saved: %rbx, %rbp, %r12-%r15
    # We use:
    # %rbx = n
    # %r12 = A (base address)
    # %r13 = ipiv (base address)
    # %r14 = k (outer loop index)
    # %r15 = i (row index for update/scale)
    # %rbp = j (column index for update)
    # %r8  = info (return value)
    # %r9  = p (pivot row index)
    # %rax, %rcx, %rdx, %rsi, %rdi, %r10, %r11 = Temporaries

    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # ipiv
    xorl    %r8d, %r8d        # info = 0
    xorq    %r14, %r14        # k = 0

.L_outer_loop_k:
    cmpq    %r14, %rbx
    jle     .L_end_outer_loop     # if k >= n, exit (signed comparison, n>0)

    # ---------- Pivot Search: find p = argmax_{i>=k} |A[i][k]| ----------
    # Initialize with i = k
    movq    %r14, %rax            # i = k
    # Compute address of A[k][k]
    movq    %r12, %rdi            # A base
    imulq   %rbx, %rax            # rax = k * n
    addq    %rax, %rdi            # rdi = A + k*n
    addq    %r14, %rdi            # rdi = &A[k][k]
    movsd   (%rdi), %xmm0         # Load A[k][k]
    andpd   .L_abs_mask(%rip), %xmm0  # |A[k][k]|
    movapd  %xmm0, %xmm1          # max_val = |A[k][k]|
    movq    %r14, %r9             # p = k
    incq    %rax                  # i = k + 1

.L_pivot_loop:
    cmpq    %rax, %rbx
    jae     .L_pivot_done         # if i >= n (unsigned), done

    # Compute address of A[i][k]
    movq    %r12, %rdi            # A base
    movq    %rax, %rcx
    imulq   %rbx, %rcx            # rcx = i * n
    addq    %rcx, %rdi
    addq    %r14, %rdi            # rdi = &A[i][k]
    movsd   (%rdi), %xmm0         # Load A[i][k]
    andpd   .L_abs_mask(%rip), %xmm0  # |A[i][k]|

    # Compare current |A[i][k]| (xmm0) with max_val (xmm1)
    # We want to update if current > max_val.
    # ucomisd %xmm1, %xmm0 sets CF=1 if xmm1 < xmm0 (max_val < current)
    ucomisd %xmm1, %xmm0
    jb      .L_pivot_update       # Jump if max_val < current (CF=1)

    jmp     .L_pivot_next

.L_pivot_update:
    movapd  %xmm0, %xmm1          # max_val = current
    movq    %rax, %r9             # p = i

.L_pivot_next:
    incq    %rax                  # i++
    jmp     .L_pivot_loop

.L_pivot_done:
    # Store pivot index: ipiv[k] = p
    movq    %r9, (%r13, %r14, 8)

    # ---------- Check for Zero Pivot ----------
    # Compute address of A[p][k]
    movq    %r12, %rdi
    movq    %r9, %rcx
    imulq   %rbx, %rcx            # rcx = p * n
    addq    %rcx, %rdi
    addq    %r14, %rdi            # rdi = &A[p][k]
    movsd   (%rdi), %xmm0         # Load A[p][k]
    xorpd   %xmm1, %xmm1          # 0.0
    ucomisd %xmm1, %xmm0          # Compare 0.0 with A[p][k]
    je      .L_pivot_zero         # If zero (ZF=1), handle zero pivot

    # ---------- Swap Rows k and p (if p != k) ----------
    cmpq    %r9, %r14
    je      .L_no_swap

    # Row k base: A + k*n
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi            # %rdi = row_k_base

    # Row p base: A + p*n
    movq    %r12, %rsi
    movq    %r9, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rsi            # %rsi = row_p_base

    xorq    %rcx, %rcx            # j = 0

.L_swap_loop:
    cmpq    %rcx, %rbx
    jge     .L_swap_done          # if j >= n, done (signed, n>0)

    # Check if we can do 4-element vector swap (AVX/YMM)
    leaq    4(%rcx), %rdx
    cmpq    %rdx, %rbx
    jl      .L_swap_scalar        # if n < j+4, use scalar

    # Vector swap 4 doubles (32 bytes)
    vmovupd (%rdi, %rcx, 8), %ymm0
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmovupd %ymm1, (%rdi, %rcx, 8)
    vmovupd %ymm0, (%rsi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_swap_loop

.L_swap_scalar:
    movsd   (%rdi, %rcx, 8), %xmm0
    movsd   (%rsi, %rcx, 8), %xmm1
    movsd   %xmm1, (%rdi, %rcx, 8)
    movsd   %xmm0, (%rsi, %rcx, 8)
    incq    %rcx
    jmp     .L_swap_loop

.L_swap_done:
.L_no_swap:

    # ---------- Scale Column k for rows i = k+1 .. n-1 ----------
    # Load pivot A[k][k] into %xmm2
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi
    addq    %r14, %rdi            # rdi = &A[k][k]
    movsd   (%rdi), %xmm2         # pivot = A[k][k]

    movq    %r14, %rax
    incq    %rax                  # i = k+1

.L_scale_loop:
    cmpq    %rax, %rbx
    jle     .L_scale_done         # if i >= n, done

    # Address of A[i][k]
    movq    %r12, %rdi
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi
    addq    %r14, %rdi            # rdi = &A[i][k]
    movsd   (%rdi), %xmm0
    divsd   %xmm2, %xmm0          # A[i][k] /= pivot
    movsd   %xmm0, (%rdi)         # Store back
    incq    %rax
    jmp     .L_scale_loop

.L_scale_done:
    jmp     .L_after_pivot_check

.L_pivot_zero:
    # If info == 0, set info = k + 1
    testq   %r8, %r8
    jnz     .L_after_pivot_check
    leaq    1(%r14), %r8          # info = k + 1

.L_after_pivot_check:

    # ---------- Update Trailing Matrix: A[i][j] -= A[i][k] * A[k][j] ----------
    # Row k base (constant for this k)
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi            # %rdi = row_k_base = A + k*n

    movq    %r14, %r15
    incq    %r15                  # i = k+1

.L_update_i_loop:
    cmpq    %r15, %rbx
    jle     .L_update_done        # if i >= n, done

    # Row i base
    movq    %r12, %rsi
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rsi            # %rsi = row_i_base = A + i*n

    # Load A[i][k] (the multiplier) into %xmm3
    movsd   (%rsi, %r14, 8), %xmm3

    leaq    1(%r14), %rbp         # j = k+1

.L_update_j_loop:
    cmpq    %rbp, %rbx
    jle     .L_update_j_done      # if j >= n, done

    # Check for vectorized remainder (4 doubles)
    leaq    4(%rbp), %rcx
    cmpq    %rcx, %rbx
    jl      .L_update_j_scalar    # if n < j+4, scalar

    # Vectorized update (AVX2)
    # %ymm0 = A[k][j:j+3]
    vmovupd (%rdi, %rbp, 8), %ymm0
    # %ymm1 = broadcast(A[i][k])
    vbroadcastsd %xmm3, %ymm1
    # %ymm2 = A[i][j:j+3]
    vmovupd (%rsi, %rbp, 8), %ymm2
    # %ymm4 = A[i][k] * A[k][j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm4
    # %ymm2 = A[i][j:j+3] - %ymm4
    vsubpd  %ymm4, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, (%rsi, %rbp, 8)
    addq    $4, %rbp
    jmp     .L_update_j_loop

.L_update_j_scalar:
    # Scalar update
    movsd   (%rdi, %rbp, 8), %xmm0      # A[k][j]
    mulsd   %xmm3, %xmm0                # A[i][k] * A[k][j]
    movsd   (%rsi, %rbp, 8), %xmm4      # A[i][j]
    subsd   %xmm0, %xmm4                # A[i][j] -= ...
    movsd   %xmm4, (%rsi, %rbp, 8)
    incq    %rbp
    jmp     .L_update_j_loop

.L_update_j_done:
    incq    %r15
    jmp     .L_update_i_loop

.L_update_done:
    incq    %r14
    jmp     .L_outer_loop_k

.L_end_outer_loop:
    # Clean up AVX state before returning (good practice for ABI compatibility)
    vzeroupper

    movq    %r8, %rax         # Return info

    # Epilogue: Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
