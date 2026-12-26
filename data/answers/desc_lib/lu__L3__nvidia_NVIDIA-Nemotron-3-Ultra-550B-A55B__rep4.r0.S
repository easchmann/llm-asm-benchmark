.section .text
.globl lu
.type lu, @function
lu:
    # Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    # Arguments: rdi = n, rsi = A, rdx = ipiv
    mov r12, rdi           # r12 = n
    mov rbp, rdx           # rbp = ipiv (preserved across calls)
    # rsi = A (base pointer, keep unchanged)

    # Load absolute value mask (clear sign bit)
    vmovapd xmm14, abs_mask(%rip)

    # Initialize loop variables
    xor r13, r13           # k = 0
    xor r14, r14           # first_zero = 0
    mov r10, r12
    shl r10, 3             # r10 = row_stride = n * 8

.L_outer_loop:
    cmp r13, r12
    jge .L_done

    # Compute row_k_start = A + k * n * 8
    mov rax, r12
    imul rax, r13
    shl rax, 3
    lea r11, [rsi + rax]   # r11 = row_k_start

    # Pivot search in column k, rows k..n-1
    lea r9, [r11 + r13*8]  # r9 = &A[k][k]
    mov r8, r13            # current row = k
    mov rbx, r12
    sub rbx, r13           # count = n - k
    vxorpd xmm0, xmm0, xmm0 # max_val = 0.0
    mov r15, r13           # max_index = k

.L_pivot_loop:
    vmovsd xmm1, [r9]
    vandpd xmm1, xmm1, xmm14   # absolute value
    vcomisd xmm1, xmm0
    jbe .L_pivot_next
    vmovsd xmm0, xmm1
    mov r15, r8
.L_pivot_next:
    add r9, r10            # next row
    inc r8
    dec rbx
    jnz .L_pivot_loop

    # Store pivot index in ipiv[k]
    mov [rbp + r13*8], r15

    # Swap rows k and p if p != k
    cmp r15, r13
    je .L_no_swap

    # row_p_start = A + p * n * 8
    mov rax, r12
    imul rax, r15
    shl rax, 3
    lea r9, [rsi + rax]    # r9 = row_p_start

    # Vector swap (chunks of 4 doubles)
    mov rbx, r12
    shr rbx, 2             # rbx = n / 4
    test rbx, rbx
    jz .L_swap_vec_done
    mov rdx, r11           # rdx = row_k pointer
.L_swap_vec:
    vmovupd ymm0, [rdx]
    vmovupd ymm1, [r9]
    vmovupd [rdx], ymm1
    vmovupd [r9], ymm0
    add rdx, 32
    add r9, 32
    dec rbx
    jnz .L_swap_vec
.L_swap_vec_done:

    # Scalar swap for remainder (n % 4)
    mov rbx, r12
    and rbx, 3
    jz .L_no_swap
.L_swap_scalar:
    vmovsd xmm0, [rdx]
    vmovsd xmm1, [r9]
    vmovsd [rdx], xmm1
    vmovsd [r9], xmm0
    add rdx, 8
    add r9, 8
    dec rbx
    jnz .L_swap_scalar

.L_no_swap:

    # Check if max absolute value is zero
    vxorpd xmm1, xmm1, xmm1
    vcomisd xmm0, xmm1
    je .L_zero_column

    # Load actual pivot value A[k][k]
    vmovsd xmm0, [r11 + r13*8]

    # Elimination for rows i = k+1 .. n-1
    mov rbx, r12
    sub rbx, r13
    dec rbx                # rbx = n - k - 1 (rows below)
    jle .L_elim_done

    # row_i_start for i = k+1
    mov r8, r11
    add r8, r10            # r8 = row_{k+1}_start

    # row_k_vec_start = row_k_start + (k+1)*8
    lea rdx, [r11 + r13*8 + 8]

.L_elim_outer:
    # Compute factor = A[i][k] / pivot
    vmovsd xmm1, [r8 + r13*8]
    vdivsd xmm1, xmm1, xmm0
    vmovsd [r8 + r13*8], xmm1   # store L factor
    vbroadcastsd ymm1, xmm1     # broadcast factor

    # Vector loop over columns j = k+1 .. n-1 step 4
    mov rcx, r12
    sub rcx, r13
    dec rcx                # total columns to update
    shr rcx, 2             # rcx = number of 4-double chunks
    test rcx, rcx
    jz .L_elim_vec_done

    # row_i_vec_start = row_i_start + (k+1)*8
    lea r9, [r8 + r13*8 + 8]

.L_elim_vec_loop:
    vmovupd ymm2, [rdx]        # load row_k segment
    vmovupd ymm3, [r9]         # load row_i segment
    vmulpd ymm2, ymm2, ymm1    # factor * row_k
    vsubpd ymm3, ymm3, ymm2    # row_i -= factor * row_k
    vmovupd [r9], ymm3         # store updated row_i
    add rdx, 32
    add r9, 32
    dec rcx
    jnz .L_elim_vec_loop

.L_elim_vec_done:
    # Remainder columns (1..3)
    mov rcx, r12
    sub rcx, r13
    dec rcx
    and rcx, 3               # rcx = remainder count
    jz .L_elim_row_done
.L_elim_scalar_loop:
    vmovsd xmm2, [rdx]
    vmovsd xmm3, [r9]
    vmulsd xmm2, xmm2, xmm1
    vsubsd xmm3, xmm3, xmm2
    vmovsd [r9], xmm3
    add rdx, 8
    add r9, 8
    dec rcx
    jnz .L_elim_scalar_loop

.L_elim_row_done:
    # Next row
    add r8, r10
    dec rbx
    jnz .L_elim_outer

.L_elim_done:
    # Advance to next column
    inc r13
    jmp .L_outer_loop

.L_zero_column:
    # Record first zero column if not already recorded
    test r14, r14
    jnz .L_next_column
    mov r14, r13
    inc r14                # first_zero = k + 1

.L_next_column:
    inc r13
    jmp .L_outer_loop

.L_done:
    mov rax, r14           # return first_zero (0 if none)

    # Epilogue
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.section .rodata
.align 32
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

.size lu, .-lu
