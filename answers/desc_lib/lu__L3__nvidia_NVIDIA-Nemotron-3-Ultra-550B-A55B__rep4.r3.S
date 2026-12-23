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

    # Arguments: rdi = n, rsi = A, rdx = ipiv
    movq %rdi, %r12           # r12 = n
    movq %rdx, %rbp           # rbp = ipiv
    # rsi = A (base pointer)

    # Load absolute value mask (clear sign bit) into xmm14
    vmovapd abs_mask(%rip), %xmm14

    # Precompute row_stride = n * 8
    movq %r12, %r15
    shlq $3, %r15             # r15 = row_stride

    # Initialize loop variables
    xorq %r13, %r13           # k = 0
    xorq %r14, %r14           # first_zero = 0

.L_outer_loop:
    cmpq %r13, %r12
    jge .L_done               # if k >= n, done

    # Compute row_k_start = A + k * row_stride
    movq %r12, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rsi,%rax), %r11    # r11 = row_k_start

    # Pivot search in column k, rows k..n-1
    # Address of A[k][k] = row_k_start + k*8
    leaq (%r11,%r13,8), %r9   # r9 = &A[k][k]
    movq %r13, %r8            # current row = k
    movq %r12, %rbx
    subq %r13, %rbx           # rbx = n - k (rows remaining)
    vxorpd %xmm0, %xmm0, %xmm0 # max_val = 0.0
    movq %r13, %r10           # max_index = k (use r10 for max_index)

.L_pivot_loop:
    vmovsd (%r9), %xmm1
    vandpd %xmm14, %xmm1, %xmm1   # absolute value
    vcomisd %xmm1, %xmm0
    jbe .L_pivot_next
    vmovapd %xmm1, %xmm0         # update max_val
    movq %r8, %r10               # update max_index
.L_pivot_next:
    addq %r15, %r9            # next row (add row_stride)
    incq %r8
    decq %rbx
    jnz .L_pivot_loop

    # Store pivot index in ipiv[k]
    movq %r10, (%rbp,%r13,8)

    # Swap rows k and p if p != k
    cmpq %r10, %r13
    je .L_no_swap

    # row_p_start = A + p * row_stride
    movq %r12, %rax
    imulq %r10, %rax
    shlq $3, %rax
    leaq (%rsi,%rax), %r9     # r9 = row_p_start

    # Vector swap (chunks of 4 doubles = 32 bytes)
    movq %r12, %rbx
    shrq $2, %rbx             # rbx = n / 4
    testq %rbx, %rbx
    jz .L_swap_vec_done
    movq %r11, %rdx           # rdx = row_k pointer
.L_swap_vec:
    vmovupd (%rdx), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm0, (%r9)
    addq $32, %rdx
    addq $32, %r9
    decq %rbx
    jnz .L_swap_vec
.L_swap_vec_done:

    # Scalar swap for remainder (n % 4)
    movq %r12, %rbx
    andq $3, %rbx
    jz .L_no_swap
.L_swap_scalar:
    vmovsd (%rdx), %xmm0
    vmovsd (%r9), %xmm1
    vmovsd %xmm1, (%rdx)
    vmovsd %xmm0, (%r9)
    addq $8, %rdx
    addq $8, %r9
    decq %rbx
    jnz .L_swap_scalar

.L_no_swap:

    # Check if max absolute value is zero
    vxorpd %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    je .L_zero_column

    # Load actual pivot value A[k][k]
    vmovsd (%r11,%r13,8), %xmm0   # pivot in xmm0

    # Elimination for rows i = k+1 .. n-1
    movq %r12, %rbx
    subq %r13, %rbx
    decq %rbx                 # rbx = n - k - 1 (rows below)
    jle .L_elim_done

    # row_i_start for i = k+1
    movq %r11, %r8
    addq %r15, %r8            # r8 = row_{k+1}_start

    # row_k_vec_start = row_k_start + (k+1)*8
    leaq 8(%r11,%r13,8), %rdx

.L_elim_outer:
    # Compute factor = A[i][k] / pivot
    vmovsd (%r8,%r13,8), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r13,8)   # store L factor
    vbroadcastsd %xmm1, %ymm1     # broadcast factor to ymm1

    # Vector loop over columns j = k+1 .. n-1 step 4
    movq %r12, %rcx
    subq %r13, %rcx
    decq %rcx                 # total columns to update
    shrq $2, %rcx             # rcx = number of 4-double chunks
    testq %rcx, %rcx
    jz .L_elim_vec_done

    # row_i_vec_start = row_i_start + (k+1)*8
    leaq 8(%r8,%r13,8), %r9

.L_elim_vec_loop:
    vmovupd (%rdx), %ymm2        # load row_k segment
    vmovupd (%r9), %ymm3         # load row_i segment
    vmulpd %ymm1, %ymm2, %ymm2   # factor * row_k
    vsubpd %ymm2, %ymm3, %ymm3   # row_i -= factor * row_k
    vmovupd %ymm3, (%r9)         # store updated row_i
    addq $32, %rdx
    addq $32, %r9
    decq %rcx
    jnz .L_elim_vec_loop

.L_elim_vec_done:
    # Remainder columns (1..3)
    movq %r12, %rcx
    subq %r13, %rcx
    decq %rcx
    andq $3, %rcx               # rcx = remainder count
    jz .L_elim_row_done
.L_elim_scalar_loop:
    vmovsd (%rdx), %xmm2
    vmovsd (%r9), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vsubsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    addq $8, %rdx
    addq $8, %r9
    decq %rcx
    jnz .L_elim_scalar_loop

.L_elim_row_done:
    # Next row
    addq %r15, %r8
    decq %rbx
    jnz .L_elim_outer

.L_elim_done:
    # Advance to next column
    incq %r13
    jmp .L_outer_loop

.L_zero_column:
    # Record first zero column if not already recorded
    testq %r14, %r14
    jnz .L_next_column
    movq %r13, %r14
    incq %r14                # first_zero = k + 1

.L_next_column:
    incq %r13
    jmp .L_outer_loop

.L_done:
    movq %r14, %rax          # return first_zero (0 if none)

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    retq

.size lu, .-lu

.section .rodata
.align 32
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
