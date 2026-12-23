.section .text
.global lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register initialization
    movq    %rdi, %r12            # r12 = n
    movq    %rsi, %r13            # r13 = A (base pointer)
    movq    %rdx, %r14            # r14 = ipiv
    xorq    %r15, %r15            # r15 = info = 0
    xorq    %rbx, %rbx            # rbx = k = 0
    imulq   $8, %r12, %r9         # r9 = stride = n * 8

    # Absolute value mask (clear sign bit) in xmm15
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm15

.L_outer_loop:
    cmpq    %r12, %rbx
    jge     .L_outer_done

    # ----------------- Pivot search for column k -----------------
    # Address of A[k][k]
    movq    %rbx, %rax
    imulq   %r9, %rax             # rax = k * stride
    addq    %r13, %rax            # rax = A + k*stride
    leaq    (%rax,%rbx,8), %rax   # rax = A[k][k]
    movsd   (%rax), %xmm0
    andpd   %xmm15, %xmm0         # xmm0 = |A[k][k]|
    movq    %rbx, %rbp            # p = k

    # Address of A[k+1][k] (first candidate)
    leaq    %r9(%rax), %r8        # r8 = A[k+1][k]
    movq    %rbx, %rcx
    incq    %rcx                  # rcx = i = k+1

.L_pivot_loop:
    cmpq    %r12, %rcx
    jge     .L_pivot_done
    movsd   (%r8), %xmm1
    andpd   %xmm15, %xmm1         # xmm1 = |A[i][k]|
    ucomisd %xmm0, %xmm1
    jbe     .L_pivot_next         # if current max >= candidate, keep
    movapd  %xmm1, %xmm0          # new max
    movq    %rcx, %rbp            # p = i
.L_pivot_next:
    addq    %r9, %r8              # next row (add stride)
    incq    %rcx
    jmp     .L_pivot_loop
.L_pivot_done:

    # Store pivot index
    movq    %rbp, (%r14,%rbx,8)

    # Load pivot value A[p][k] (original, not absolute) to test for zero
    movq    %rbp, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    movsd   (%rax), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .L_pivot_zero

    # ----------------- Swap rows k and p (if p != k) -----------------
    cmpq    %rbx, %rbp
    je      .L_no_swap

    # Row k base
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    movq    %rax, %r8             # r8 = row_k base
    # Row p base
    movq    %rbp, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    movq    %rax, %r10            # r10 = row_p base

    xorq    %rax, %rax            # column offset
.L_swap_loop:
    cmpq    %r9, %rax             # stride = n*8
    jge     .L_swap_done
    vmovupd (%r8,%rax), %ymm0
    vmovupd (%r10,%rax), %ymm1
    vmovupd %ymm0, (%r10,%rax)
    vmovupd %ymm1, (%r8,%rax)
    addq    $32, %rax             # 4 doubles = 32 bytes
    jmp     .L_swap_loop
.L_swap_done:
.L_no_swap:

    # ----------------- Scale column k for rows i = k+1 .. n-1 -----------------
    # Pivot at A[k][k]
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    leaq    (%rax,%rbx,8), %rax
    movsd   (%rax), %xmm0         # xmm0 = pivot
    # Address of A[k+1][k]
    leaq    %r9(%rax), %r8
    movq    %rbx, %rcx
    incq    %rcx                  # rcx = i = k+1
.L_scale_loop:
    cmpq    %r12, %rcx
    jge     .L_scale_done
    movsd   (%r8), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)
    addq    %r9, %r8
    incq    %rcx
    jmp     .L_scale_loop
.L_scale_done:
    jmp     .L_after_info

.L_pivot_zero:
    testq   %r15, %r15
    jnz     .L_after_info
    leaq    1(%rbx), %rax
    movq    %rax, %r15            # info = k+1

.L_after_info:
    # ----------------- Rank-1 update: A[i][j] -= A[i][k] * A[k][j] for i,j > k -----------------
    # Row k part (starting at column k+1)
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    leaq    8(%rax,%rbx,8), %r10  # r10 = A[k][k+1]

    # Number of columns to update: n - k - 1
    movq    %r12, %r11
    subq    %rbx, %r11
    decq    %r11                  # r11 = col_count
    testq   %r11, %r11
    jle     .L_update_done

    # Factor address for first row (i = k+1): A[k+1][k]
    movq    %rbx, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    leaq    (%rax,%rbx,8), %rax   # A[k][k]
    leaq    %r9(%rax), %r8        # r8 = A[k+1][k]
    # Row i part for first row: A[k+1][k+1] = factor_addr + 8
    leaq    8(%r8), %rsi          # rsi = row_i_part
    movq    %rbx, %rcx
    incq    %rcx                  # rcx = i = k+1

.L_update_outer:
    cmpq    %r12, %rcx
    jge     .L_update_done
    movsd   (%r8), %xmm0          # factor = A[i][k]
    vbroadcastsd %xmm0, %ymm0     # broadcast factor to ymm0
    xorq    %rdx, %rdx            # column offset (bytes)
    movq    %r11, %rax            # remaining columns

.L_update_inner_vec:
    cmpq    $4, %rax
    jl      .L_update_inner_scalar
    vmovupd (%r10,%rdx), %ymm1    # load 4 elements from pivot row
    vmulpd  %ymm0, %ymm1, %ymm1   # factor * pivot_row
    vmovupd (%rsi,%rdx), %ymm2    # load 4 elements from current row
    vsubpd  %ymm1, %ymm2, %ymm2   # current - factor*pivot
    vmovupd %ymm2, (%rsi,%rdx)    # store
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .L_update_inner_vec

.L_update_inner_scalar:
    testq   %rax, %rax
    jz      .L_update_next_row
    movsd   (%r10,%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rsi,%rdx), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi,%rdx)
    addq    $8, %rdx
    decq    %rax
    jmp     .L_update_inner_scalar

.L_update_next_row:
    addq    %r9, %r8              # next factor address (add stride)
    addq    %r9, %rsi             # next row_i_part address (add stride)
    incq    %rcx
    jmp     .L_update_outer

.L_update_done:
    incq    %rbx
    jmp     .L_outer_loop

.L_outer_done:
    movq    %r15, %rax            # return info

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
