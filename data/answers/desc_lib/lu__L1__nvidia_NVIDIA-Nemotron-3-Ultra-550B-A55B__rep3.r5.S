.section .rodata
.align 32
.L_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # Mask for absolute value of doubles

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

    # Register Assignment:
    # %rdi = n, %rsi = A, %rdx = ipiv (System V ABI args)
    # %rbx = n (preserved)
    # %r12 = A base address (preserved)
    # %r13 = ipiv base address (preserved)
    # %r14 = k (outer loop index, preserved)
    # %r15 = i (row index for update/scale, preserved)
    # %rbp = j (column index for update, preserved)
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
    jle     .L_end_outer_loop     # if k >= n, exit

    # ---------- Pivot Search: find p = argmax_{i>=k} |A[i][k]| ----------
    # i = k
    movq    %r14, %rax            # rax = k
    imulq   %rbx, %rax            # rax = k * n
    addq    %r14, %rax            # rax = k*n + k (element index of A[k][k])
    movsd   (%r12, %rax, 8), %xmm0    # Load A[k][k]
    andpd   .L_abs_mask(%rip), %xmm0  # |A[k][k]|
    movapd  %xmm0, %xmm1          # max_val = |A[k][k]|
    movq    %r14, %r9             # p = k

    # i = k + 1
    addq    %rbx, %rax            # rax = (k+1)*n + k (index of A[k+1][k])

.L_pivot_loop:
    cmpq    %rax, %rbx
    jae     .L_pivot_done         # if i >= n (using index comparison heuristic, but better use explicit i)
    # Actually, rax is element index. Max index is (n-1)*n + (n-1) < n*n.
    # We need to check row index i < n.
    # Current rax corresponds to row i = k + 1 + iteration.
    # Let's track row index explicitly in a register.
    # Simpler: use %r10 for row index i.
    # Rewriting pivot loop with explicit row index.

    # --- Rewritten Pivot Search ---
    movq    %r14, %r10            # i = k
    # Load A[k][k]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax            # rax = k*n + k
    movsd   (%r12, %rax, 8), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0
    movapd  %xmm0, %xmm1
    movq    %r14, %r9             # p = k
    incq    %r10                  # i = k + 1

.L_pivot_loop:
    cmpq    %r10, %rbx
    jae     .L_pivot_done         # if i >= n, done

    # Compute index for A[i][k]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax            # rax = i*n + k
    movsd   (%r12, %rax, 8), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0

    ucomisd %xmm1, %xmm0          # Compare max_val (xmm1) with current (xmm0)
    jb      .L_pivot_update       # Jump if max_val < current (CF=1)

    jmp     .L_pivot_next

.L_pivot_update:
    movapd  %xmm0, %xmm1
    movq    %r10, %r9             # p = i

.L_pivot_next:
    incq    %r10
    jmp     .L_pivot_loop

.L_pivot_done:
    # Store pivot index: ipiv[k] = p
    movq    %r9, (%r13, %r14, 8)

    # ---------- Check for Zero Pivot ----------
    # Compute A[p][k]
    movq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax            # rax = p*n + k
    movsd   (%r12, %rax, 8), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .L_pivot_zero

    # ---------- Swap Rows k and p (if p != k) ----------
    cmpq    %r9, %r14
    je      .L_no_swap

    # Row k base pointer: &A[k][0]
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rdi     # %rdi = row_k_base

    # Row p base pointer: &A[p][0]
    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rsi     # %rsi = row_p_base

    xorq    %rcx, %rcx            # j = 0

.L_swap_loop:
    cmpq    %rcx, %rbx
    jge     .L_swap_done          # if j >= n, done

    # Vector swap 4 doubles (32 bytes) if possible
    leaq    4(%rcx), %rdx
    cmpq    %rdx, %rbx
    jl      .L_swap_scalar        # if n < j+4, scalar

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
    # Load pivot A[k][k]
    movq    %r14, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax            # rax = k*n + k
    movsd   (%r12, %rax, 8), %xmm2    # pivot = A[k][k]

    movq    %r14, %r15
    incq    %r15                  # i = k+1

.L_scale_loop:
    cmpq    %r15, %rbx
    jle     .L_scale_done         # if i >= n, done

    # Address of A[i][k]
    movq    %r15, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax            # rax = i*n + k
    movsd   (%r12, %rax, 8), %xmm0
    divsd   %xmm2, %xmm0          # A[i][k] /= pivot
    movsd   %xmm0, (%r12, %rax, 8)
    incq    %r15
    jmp     .L_scale_loop

.L_scale_done:
    jmp     .L_after_pivot_check

.L_pivot_zero:
    testq   %r8, %r8
    jnz     .L_after_pivot_check
    leaq    1(%r14), %r8          # info = k + 1

.L_after_pivot_check:

    # ---------- Update Trailing Matrix ----------
    # Row k base pointer
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rdi     # %rdi = &A[k][0]

    movq    %r14, %r15
    incq    %r15                  # i = k+1

.L_update_i_loop:
    cmpq    %r15, %rbx
    jle     .L_update_done        # if i >= n, done

    # Row i base pointer
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax, 8), %rsi     # %rsi = &A[i][0]

    # Load multiplier A[i][k]
    movsd   (%rsi, %r14, 8), %xmm3    # %rsi + k*8 = A[i][k]

    leaq    1(%r14), %rbp         # j = k+1

.L_update_j_loop:
    cmpq    %rbp, %rbx
    jle     .L_update_j_done      # if j >= n, done

    # Vectorized update (4 doubles) if possible
    leaq    4(%rbp), %rcx
    cmpq    %rcx, %rbx
    jl      .L_update_j_scalar    # if n < j+4, scalar

    vmovupd (%rdi, %rbp, 8), %ymm0    # A[k][j:j+3]
    vbroadcastsd %xmm3, %ymm1         # Broadcast A[i][k]
    vmovupd (%rsi, %rbp, 8), %ymm2    # A[i][j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm4       # ymm4 = A[k][j:j+3] * A[i][k]
    vsubpd  %ymm4, %ymm2, %ymm2       # ymm2 = A[i][j:j+3] - ymm4
    vmovupd %ymm2, (%rsi, %rbp, 8)    # Store back
    addq    $4, %rbp
    jmp     .L_update_j_loop

.L_update_j_scalar:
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
    vzeroupper

    movq    %r8, %rax         # Return info

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
