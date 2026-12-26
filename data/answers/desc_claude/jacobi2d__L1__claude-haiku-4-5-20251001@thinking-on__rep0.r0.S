.text
.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov rdi, r14        # r14 = tsteps
    mov rsi, r15        # r15 = n
    # rdx = A (preserved)
    # rcx = B (preserved)
    
    # Check tsteps > 0
    cmp $0, r14
    jle .Lend
    
    # Check n >= 3
    cmp $3, r15
    jl .Lend
    
    # Precompute n-1 for loop bounds
    lea -1(r15), rbx    # rbx = n - 1
    
.Ltstep_loop:
    # Phase 1: Compute B from A
    mov $1, r12         # i = 1
    
.Li_loop_b:
    cmp rbx, r12
    jge .Li_loop_a_start
    
    mov $1, r13         # j = 1
    
.Lj_loop_b:
    cmp rbx, r13
    jge .Li_loop_b_next
    
    # Compute linear index: i*n + j
    mov r12, rax
    imul r15, rax
    add r13, rax        # rax = i*n + j
    
    # Load A[i][j]
    movsd (rdx, rax, 8), xmm0
    
    # Add A[i-1][j] = A[(i-1)*n + j]
    mov rax, r8
    sub r15, r8
    addsd (rdx, r8, 8), xmm0
    
    # Add A[i+1][j] = A[(i+1)*n + j]
    mov rax, r8
    add r15, r8
    add r15, r8
    addsd (rdx, r8, 8), xmm0
    
    # Add A[i][j-1] = A[i*n + j - 1]
    mov rax, r8
    dec r8
    addsd (rdx, r8, 8), xmm0
    
    # Add A[i][j+1] = A[i*n + j + 1]
    inc r8
    inc r8
    addsd (rdx, r8, 8), xmm0
    
    # Multiply sum by 0.2
    movsd .L0p2(%rip), xmm1
    mulsd xmm1, xmm0
    
    # Store result in B[i][j]
    movsd xmm0, (rcx, rax, 8)
    
    inc r13
    jmp .Lj_loop_b
    
.Li_loop_b_next:
    inc r12
    jmp .Li_loop_b
    
.Li_loop_a_start:
    # Phase 2: Compute A from B
    mov $1, r12         # i = 1
    
.Li_loop_a:
    cmp rbx, r12
    jge .Ltstep_loop_next
    
    mov $1, r13         # j = 1
    
.Lj_loop_a:
    cmp rbx, r13
    jge .Li_loop_a_next
    
    # Compute linear index: i*n + j
    mov r12, rax
    imul r15, rax
    add r13, rax        # rax = i*n + j
    
    # Load B[i][j]
    movsd (rcx, rax, 8), xmm0
    
    # Add B[i-1][j] = B[(i-1)*n + j]
    mov rax, r8
    sub r15, r8
    addsd (rcx, r8, 8), xmm0
    
    # Add B[i+1][j] = B[(i+1)*n + j]
    mov rax, r8
    add r15, r8
    add r15, r8
    addsd (rcx, r8, 8), xmm0
    
    # Add B[i][j-1] = B[i*n + j - 1]
    mov rax, r8
    dec r8
    addsd (rcx, r8, 8), xmm0
    
    # Add B[i][j+1] = B[i*n + j + 1]
    inc r8
    inc r8
    addsd (rcx, r8, 8), xmm0
    
    # Multiply sum by 0.2
    movsd .L0p2(%rip), xmm1
    mulsd xmm1, xmm0
    
    # Store result in A[i][j]
    movsd xmm0, (rdx, rax, 8)
    
    inc r13
    jmp .Lj_loop_a
    
.Li_loop_a_next:
    inc r12
    jmp .Li_loop_a
    
.Ltstep_loop_next:
    dec r14
    jnz .Ltstep_loop
    
.Lend:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.section .rodata
.align 8
.L0p2:
    .double 0.2
