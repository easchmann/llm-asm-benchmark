.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = n (long)
    # %rsi = A (double*)
    # %rdx = ipiv (long*)
    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # ipiv
    xorq %r15, %r15          # info = 0

    # Precompute row stride in bytes: n * 8
    leaq (,%r12,8), %r10     # %r10 = row_stride

    # Mask for absolute value (clear sign bit)
    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm14        # %xmm14 = 0x7fffffffffffffff (low 64 bits)

    xorq %rbx, %rbx          # k = 0

.k_loop:
    cmpq %r12, %rbx
    jge .k_loop_end

    # r9 = k * 8
    leaq (,%rbx,8), %r9

    # ---- Pivot search: find p >= k maximizing |A[i][k]| ----
    # Address of A[k][k]
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rsi
    addq %r9, %rsi           # %rsi = &A[k][k]

    xorpd %xmm0, %xmm0       # max_val = 0.0
    movq %rbx, %r11          # max_idx = k
    movq %rsi, %r8           # current element pointer
    movq %rbx, %rcx          # i = k

.pivot_loop:
    cmpq %r12, %rcx
    jge .pivot_done

    movsd (%r8), %xmm1
    andpd %xmm14, %xmm1      # absolute value
    ucomisd %xmm0, %xmm1     # compare max_val (xmm0) with current (xmm1)
    jbe .pivot_next          # if current <= max, skip
    movsd %xmm1, %xmm0       # update max_val
    movq %rcx, %r11          # update max_idx
.pivot_next:
    addq %r10, %r8           # next row same column
    incq %rcx
    jmp .pivot_loop

.pivot_done:
    # Store pivot index
    movq %r11, (%r14,%rbx,8)

    # Check if pivot is zero (max_val == 0)
    movq %xmm0, %rax
    testq %rax, %rax
    jz .pivot_zero

    # ---- Pivot non-zero: swap rows k and p if needed ----
    cmpq %r11, %rbx
    je .no_swap

    # Row k base
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rsi
    # Row p base
    movq %r11, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rdi
    movq %r12, %rcx          # number of doubles to swap

.swap_vec_loop:
    cmpq $4, %rcx
    jl .swap_scalar_loop
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm0, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    subq $4, %rcx
    jmp .swap_vec_loop

.swap_scalar_loop:
    testq %rcx, %rcx
    jz .no_swap
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    movsd %xmm1, (%rsi)
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .swap_scalar_loop

.no_swap:
    # ---- Divide column k below diagonal by A[k][k] ----
    # Load A[k][k] (after swap)
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rsi
    addq %r9, %rsi
    movsd (%rsi), %xmm0      # pivot value

    movq %rbx, %rcx
    incq %rcx                # i = k+1

.div_loop:
    cmpq %r12, %rcx
    jge .div_done

    movq %rcx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rsi
    addq %r9, %rsi           # &A[i][k]
    movsd (%rsi), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    incq %rcx
    jmp .div_loop

.div_done:
    jmp .update_step

.pivot_zero:
    # If info == 0, set info = k+1
    cmpq $0, %r15
    jne .update_step
    leaq 1(%rbx), %r15

.update_step:
    # ---- Rank-1 update: A[i][j] -= A[i][k] * A[k][j] for i,j > k ----
    movq %rbx, %rcx
    incq %rcx                # i = k+1

.update_i_loop:
    cmpq %r12, %rcx
    jge .k_loop_increment

    # factor = A[i][k]
    movq %rcx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rsi
    addq %r9, %rsi           # &A[i][k]
    movsd (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm2
    movapd %xmm1, %xmm3      # save factor for scalar loop

    # Row i pointer to column k+1
    leaq 8(%rsi), %r8
    # Row k pointer to column k+1
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r13,%rax), %rdi
    addq %r9, %rdi
    addq $8, %rdi            # &A[k][k+1]

    # Remaining columns = n - k - 1
    movq %r12, %rax
    subq %rbx, %rax
    decq %rax
    movq %rax, %rdx

.update_j_vec:
    cmpq $4, %rdx
    jl .update_j_scalar
    vmovupd (%rdi), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd (%r8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    addq $32, %rdi
    addq $32, %r8
    subq $4, %rdx
    jmp .update_j_vec

.update_j_scalar:
    testq %rdx, %rdx
    jz .update_i_next
    movsd (%rdi), %xmm0          # A[k][j]
    mulsd %xmm3, %xmm0           # factor * A[k][j]
    movsd (%r8), %xmm4           # A[i][j]
    subsd %xmm0, %xmm4           # A[i][j] - factor*A[k][j]
    movsd %xmm4, (%r8)
    addq $8, %rdi
    addq $8, %r8
    decq %rdx
    jnz .update_j_scalar

.update_i_next:
    incq %rcx
    jmp .update_i_loop

.k_loop_increment:
    incq %rbx
    jmp .k_loop

.k_loop_end:
    movq %r15, %rax          # return info

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lu, .-lu
