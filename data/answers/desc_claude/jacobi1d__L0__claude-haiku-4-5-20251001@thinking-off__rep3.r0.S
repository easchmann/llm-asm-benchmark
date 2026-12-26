.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test rdi, rdi
    jle .Lreturn
    
    # Check if n <= 2 (can't process interior points)
    cmp rsi, 3
    jl .Lreturn
    
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    
    # r12 = A, r13 = B, rbx = n
    mov r12, rdx
    mov r13, rcx
    mov rbx, rsi
    
    # rax will be the timestep counter
    xor rax, rax
    
.Ltstep_loop:
    cmp rax, rdi
    jge .Ldone
    
    # ========== First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ==========
    # i = 1
    mov rcx, 1
    
.Lfirst_loop:
    cmp rcx, rbx
    jge .Lswap
    sub rcx, 1  # Check i < n - 1, which is i < rbx - 1
    cmp rcx, rbx
    jge .Lswap
    add rcx, 1
    
    # Load A[i-1], A[i], A[i+1]
    mov rax, rcx
    dec rax
    movsd xmm0, [r12 + rax*8]    # A[i-1]
    
    movsd xmm1, [r12 + rcx*8]    # A[i]
    
    mov rax, rcx
    inc rax
    movsd xmm2, [r12 + rax*8]    # A[i+1]
    
    # Sum them: xmm0 = A[i-1] + A[i] + A[i+1]
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    # Divide by 3.0
    movsd xmm1, [.LC0]           # Load 3.0
    divsd xmm0, xmm1
    
    # Store in B[i]
    movsd [r13 + rcx*8], xmm0
    
    inc rcx
    jmp .Lfirst_loop
    
.Lswap:
    # ========== Second loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ==========
    # i = 1
    mov rcx, 1
    
.Lsecond_loop:
    cmp rcx, rbx
    jge .Lnext_tstep
    sub rcx, 1
    cmp rcx, rbx
    jge .Lnext_tstep
    add rcx, 1
    
    # Load B[i-1], B[i], B[i+1]
    mov rax, rcx
    dec rax
    movsd xmm0, [r13 + rax*8]    # B[i-1]
    
    movsd xmm1, [r13 + rcx*8]    # B[i]
    
    mov rax, rcx
    inc rax
    movsd xmm2, [r13 + rax*8]    # B[i+1]
    
    # Sum them: xmm0 = B[i-1] + B[i] + B[i+1]
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    # Divide by 3.0
    movsd xmm1, [.LC0]           # Load 3.0
    divsd xmm0, xmm1
    
    # Store in A[i]
    movsd [r12 + rcx*8], xmm0
    
    inc rcx
    jmp .Lsecond_loop
    
.Lnext_tstep:
    inc rax
    jmp .Ltstep_loop
    
.Ldone:
    pop r13
    pop r12
    pop rbx
    
.Lreturn:
    ret

.section .rodata
.align 8
.LC0:
    .double 3.0
