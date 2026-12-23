.section .text
.globl trmm

trmm:
    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    
    # We'll implement the triple nested loop
    # for i = 0 to m-1
    #   for j = 0 to n-1
    #     for k = i+1 to m-1
    #       B[i*n + j] += A[k*m + i] * B[k*n + j]
    #     B[i*n + j] *= alpha
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi            # r12 = m
    mov r13, rsi            # r13 = n
    movsd [rsp - 8], xmm0   # Save alpha on stack
    mov r14, rdx            # r14 = A
    mov r15, rcx            # r15 = B
    
    # Check if m < 1 or n < 1
    cmp r12, 1
    jl .Ldone
    cmp r13, 1
    jl .Ldone
    
    # Outer loop: for i = 0 to m-1
    xor r8, r8              # r8 = i
    
.Li_loop:
    cmp r8, r12
    jge .Ldone
    
    # Middle loop: for j = 0 to n-1
    xor r9, r9              # r9 = j
    
.Lj_loop:
    cmp r9, r13
    jge .Li_next
    
    # Load B[i*n + j] into xmm1
    mov rax, r8
    imul rax, r13           # rax = i * n
    add rax, r9             # rax = i*n + j
    movsd xmm1, [r15 + rax*8]  # xmm1 = B[i*n + j]
    
    # Inner loop: for k = i+1 to m-1
    mov r10, r8
    add r10, 1              # r10 = i + 1
    
.Lk_loop:
    cmp r10, r12
    jge .Lk_done
    
    # Load A[k*m + i]
    mov rax, r10
    imul rax, r12           # rax = k * m
    add rax, r8             # rax = k*m + i
    movsd xmm2, [r14 + rax*8]  # xmm2 = A[k*m + i]
    
    # Load B[k*n + j]
    mov rax, r10
    imul rax, r13           # rax = k * n
    add rax, r9             # rax = k*n + j
    movsd xmm3, [r15 + rax*8]  # xmm3 = B[k*n + j]
    
    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    mulsd xmm2, xmm3        # xmm2 = A[k*m + i] * B[k*n + j]
    addsd xmm1, xmm2        # xmm1 += xmm2
    
    inc r10
    jmp .Lk_loop
    
.Lk_done:
    # B[i*n + j] *= alpha
    movsd xmm0, [rsp - 8]   # Load alpha
    mulsd xmm1, xmm0        # xmm1 *= alpha
    
    # Store result back to B[i*n + j]
    mov rax, r8
    imul rax, r13           # rax = i * n
    add rax, r9             # rax = i*n + j
    movsd [r15 + rax*8], xmm1  # B[i*n + j] = xmm1
    
    inc r9
    jmp .Lj_loop
    
.Li_next:
    inc r8
    jmp .Li_loop
    
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
