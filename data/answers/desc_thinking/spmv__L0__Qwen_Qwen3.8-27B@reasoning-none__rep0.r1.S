    .text
    .globl spmv
    .type spmv, @function
    .align 16
spmv:
    # System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # [rsp+8] = y

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Set up frame pointer
    mov rbp, rsp

    # Load arguments into registers
    # r12 = nrows
    mov r12, rdi
    # r14 = rowptr
    mov r14, rdx
    # r15 = col
    mov r15, rcx
    # rbx = val
    mov rbx, r8
    # r11 = x
    mov r11, r9
    # r10 = y (7th argument, at [rsp+56] after 6 pushes of 8 bytes each)
    # After 6 pushes, rsp = original_rsp - 48
    # Return address is at [rsp+48]
    # 7th arg was at original_rsp+8, which is now at [rsp+48+8] = [rsp+56]
    mov r10, [rsp+56]

    # Main loop over rows: i from 0 to nrows-1
    xor r13d, r13d          # r13 = i = 0

.Lrow_loop:
    # Check if i >= nrows
    cmp r13, r12
    jge .Ldone

    # Load rowptr[i] and rowptr[i+1]
    mov rax, [r14 + r13*8]       # rax = rowptr[i]
    mov rcx, [r14 + r13*8 + 8]   # rcx = rowptr[i+1]

    # If row is empty, y[i] = 0.0
    cmp rax, rcx
    je .Lstore_zero

    # Inner loop: sum val[k] * x[col[k]] for k in [rowptr[i], rowptr[i+1])
    # rax = current k, rcx = end
    xorps xmm0, xmm0             # xmm0 = accumulator (sum)

.Linner_loop:
    # Load column index
    mov rdx, [r15 + rax*8]       # rdx = col[k]

    # Load x[col[k]]
    movsd xmm1, [r11 + rdx*8]    # xmm1 = x[col[k]]

    # Load val[k]
    movsd xmm2, [rbx + rax*8]    # xmm2 = val[k]

    # Multiply and add
    mulsd xmm1, xmm2             # xmm1 = val[k] * x[col[k]]
    addsd xmm0, xmm1             # xmm0 += val[k] * x[col[k]]

    # Next k
    inc rax
    cmp rax, rcx
    jl .Linner_loop

    # Store result
    movsd [r10 + r13*8], xmm0

    # Next row
    inc r13
    jmp .Lrow_loop

.Lstore_zero:
    # Store 0.0 to y[i]
    xorps xmm0, xmm0
    movsd [r10 + r13*8], xmm0

    # Next row
    inc r13
    jmp .Lrow_loop

.Ldone:
    # Restore registers in reverse order of push
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp

    ret

    .size spmv, .-spmv
