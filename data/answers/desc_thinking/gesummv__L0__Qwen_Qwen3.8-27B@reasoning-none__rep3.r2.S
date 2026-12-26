.globl gesummv
.type gesummv, @function
gesummv:
    # System V x86-64 calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = B
    # r8 = tmp
    # r9 = x
    # [rsp+8] = y (8th argument)
    
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp
    sub rsp, 32
    
    # Save alpha and beta to stack
    movsd [rbp-8], xmm0   # alpha
    movsd [rbp-16], xmm1  # beta
    
    # Load y pointer from stack
    # At function entry, y is at [rsp+8]
    # After pushing 6 registers (48 bytes), rbp = rsp + 48
    # So original [rsp+8] is now at [rbp+8]
    mov r12, [rbp+8]  # r12 = y
    
    # Now:
    # rdi = n
    # rdx = A
    # rcx = B
    # r8 = tmp
    # r9 = x
    # r12 = y
    # [rbp-8] = alpha
    # [rbp-16] = beta
    
    mov r14, rdi
    test r14, r14
    jle .Lend
    
    mov r13, 0    # r13 = i
    
.Louter_loop:
    # Initialize accumulators
    xorpd xmm5, xmm5  # tmp_accum
    xorpd xmm6, xmm6  # y_accum
    
    # Compute i * n
    mov rax, r13
    imul rax, r14
    lea r11, [rdx + rax*8]  # r11 = &A[i*n]
    lea r10, [rcx + rax*8]  # r10 = &B[i*n]
    
    mov r15, 0    # r15 = j
    
.Linner_loop:
    # Load x[j]
    movsd xmm7, [r9 + r15*8]
    
    # tmp_accum += A[i*n+j] * x[j]
    movsd xmm0, [r11 + r15*8]
    mulsd xmm0, xmm7
    addsd xmm5, xmm0
    
    # y_accum += B[i*n+j] * x[j]
    movsd xmm0, [r10 + r15*8]
    mulsd xmm0, xmm7
    addsd xmm6, xmm0
    
    inc r15
    cmp r15, r14
    jl .Linner_loop
    
    # y[i] = alpha * tmp[i] + beta * y_accum
    movsd xmm0, [rbp-8]   # alpha
    mulsd xmm0, xmm5       # alpha * tmp[i]
    
    movsd xmm1, [rbp-16]  # beta
    mulsd xmm1, xmm6       # beta * y_accum
    
    addsd xmm0, xmm1       # result
    
    # Store y[i]
    movsd [r12 + r13*8], xmm0
    
    # Store tmp[i]
    movsd [r8 + r13*8], xmm5
    
    inc r13
    cmp r13, r14
    jl .Louter_loop
    
.Lend:
    leave
    ret

.size gesummv, .-gesummv
