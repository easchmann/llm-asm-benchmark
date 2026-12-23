.section .rodata
.align 32
.L_abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff   # mask to clear sign bit of double

.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rbx = n
    # %r12 = A (base pointer)
    # %r13 = ipiv (base pointer)
    # %r14 = k (outer loop index)
    # %r15 = i (middle loop index)
    # %r8  = info (return value)
    # %rbp = j (inner loop index) / temporary
    # %rdi, %rsi, %rdx, %rcx, %rax, %r9, %r10, %r11 = temporaries

    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # ipiv
    xorl    %r8d, %r8d        # info = 0
    xorq    %r14, %r14        # k = 0

.L_outer_loop_k:
    cmpq    %r14, %rbx
    jle     .L_end_outer_loop     # exit if k >= n

    # ---------- Pivot search: find p = argmax_{i>=k} |A[i][k]| ----------
    # Start with i = k
    movq    %r14, %rax        # i = k
    movq    %r12, %rdi        # A base
    movq    %r14, %rcx
    imulq   %rbx, %rcx        # rcx = k * n
    addq    %rcx, %rdi
    addq    %r14, %rdi        # rdi = &A[k][k]
    movsd   (%rdi), %xmm0     # A[k][k]
    andpd   .L_abs_mask(%rip), %xmm0   # |A[k][k]|
    movapd  %xmm0, %xmm1      # max_val = |A[k][k]|
    movq    %r14, %r9         # p = k
    incq    %rax              # i = k+1

.L_pivot_loop:
    cmpq    %rax, %rbx
    jae     .L_pivot_done     # exit if i >= n (unsigned)
    # Compute address of A[i][k]
    movq    %r12, %rdi
    movq    %rax, %rcx
    imulq   %rbx, %rcx        # rcx = i * n
    addq    %rcx, %rdi
    addq    %r14, %rdi        # rdi = &A[i][k]
    movsd   (%rdi), %xmm0
    andpd   .L_abs_mask(%rip), %xmm0   # |A[i][k]|
    ucomisd %xmm1, %xmm0      # compare max_val (xmm1) with |A[i][k]| (xmm0)
    jb      .L_pivot_update   # if |A[i][k]| > max_val (CF=1), update
    jmp     .L_pivot_next
.L_pivot_update:
    movapd  %xmm0, %xmm1      # new max_val
    movq    %rax, %r9         # new p
.L_pivot_next:
    incq    %rax
    jmp     .L_pivot_loop

.L_pivot_done:
    # Store ipiv[k] = p
    movq    %r9, (%r13, %r14, 8)

    # Check if A[p][k] != 0
    movq    %r12, %rdi
    movq    %r9, %rcx
    imulq   %rbx, %rcx        # rcx = p * n
    addq    %rcx, %rdi
    addq    %r14, %rdi        # rdi = &A[p][k]
    movsd   (%rdi), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .L_pivot_zero

    # ---------- Swap rows k and p if p != k ----------
    cmpq    %r9, %r14
    je      .L_no_swap

    # Row k base: A + k*n
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi        # %rdi = row_k_base
    # Row p base: A + p*n
    movq    %r12, %rsi
    movq    %r9, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rsi        # %rsi = row_p_base
    xorq    %rcx, %rcx        # j = 0

.L_swap_loop:
    cmpq    %rcx, %rbx
    jle     .L_swap_done
    leaq    4(%rcx), %rdx
    cmpq    %rdx, %rbx
    jb      .L_swap_scalar    # if n < j+4, use scalar
    # Vector swap 4 doubles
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

    # ---------- Scale column k for rows i = k+1 .. n-1 ----------
    # Load A[k][k] into %xmm2
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi
    addq    %r14, %rdi        # %rdi = &A[k][k]
    movsd   (%rdi), %xmm2

    movq    %r14, %rax
    incq    %rax              # i = k+1

.L_scale_loop:
    cmpq    %rax, %rbx
    jle     .L_scale_done
    # Address of A[i][k]
    movq    %r12, %rdi
    movq    %rax, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi
    addq    %r14, %rdi        # %rdi = &A[i][k]
    movsd   (%rdi), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdi)
    incq    %rax
    jmp     .L_scale_loop

.L_scale_done:
    jmp     .L_after_pivot_check

.L_pivot_zero:
    # If info == 0, set info = k+1
    testq   %r8, %r8
    jnz     .L_after_pivot_check
    movq    %r14, %r8
    incq    %r8               # info = k+1

.L_after_pivot_check:

    # ---------- Update trailing matrix: A[i][j] -= A[i][k] * A[k][j] ----------
    # Row k base (constant for this k)
    movq    %r12, %rdi
    movq    %r14, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rdi        # %rdi = row_k_base = A + k*n

    movq    %r14, %r15
    incq    %r15              # i = k+1

.L_update_i_loop:
    cmpq    %r15, %rbx
    jle     .L_update_done

    # Row i base
    movq    %r12, %rsi
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    addq    %rcx, %rsi        # %rsi = row_i_base = A + i*n

    # Load A[i][k] into %xmm3
    movsd   (%rsi, %r14, 8), %xmm3

    leaq    1(%r14), %rbp     # j = k+1

.L_update_j_loop:
    cmpq    %rbp, %rbx
    jle     .L_update_j_done

    leaq    4(%rbp), %rcx
    cmpq    %rcx, %rbx
    jb      .L_update_j_scalar   # if n < j+4, use scalar

    # Vectorized: process 4 doubles
    vmovupd (%rdi, %rbp, 8), %ymm0          # A[k][j:j+3]
    vbroadcastsd %xmm3, %ymm1               # broadcast A[i][k]
    vmovupd (%rsi, %rbp, 8), %ymm2          # A[i][j:j+3]
    vmulpd  %ymm0, %ymm1, %ymm4             # %ymm4 = A[i][k] * A[k][j:j+3]
    vsubpd  %ymm4, %ymm2, %ymm2             # %ymm2 = A[i][j:j+3] - %ymm4
    vmovupd %ymm2, (%rsi, %rbp, 8)          # store back
    addq    $4, %rbp
    jmp     .L_update_j_loop

.L_update_j_scalar:
    # Scalar remainder
    movsd   (%rdi, %rbp, 8), %xmm0          # A[k][j]
    mulsd   %xmm3, %xmm0                    # A[i][k] * A[k][j]
    movsd   (%rsi, %rbp, 8), %xmm4          # A[i][j]
    subsd   %xmm0, %xmm4                    # A[i][j] -= ...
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
    movq    %r8, %rax         # return info

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
