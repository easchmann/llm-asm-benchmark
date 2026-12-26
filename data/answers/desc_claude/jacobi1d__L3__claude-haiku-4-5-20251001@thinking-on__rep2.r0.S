.globl jacobi1d

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %rbp
    
    # Load arguments into preserved registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %rbp      # rbp = B
    
    # Check if n >= 3 and tsteps > 0
    cmp $3, %r13
    jl .exit
    cmp $0, %r12
    jle .exit
    
    # Preload the constant 1/3
    movsd .div3(%rip), %xmm3
    
    # Main loop: repeat tsteps times
    xor %r8, %r8        # r8 = tstep counter
.tstep_loop:
    cmp %r12, %r8
    jge .exit
    
    # Phase 1: Update B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1 to n-2
    mov $1, %r9         # r9 = i (start from 1)
.update_b_loop:
    mov %r9, %rax
    add $1, %rax        # Check if i+1 < n
    cmp %r13, %rax
    jge .update_b_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r9, %rax
    sub $1, %rax
    movsd (%r14,%rax,8), %xmm0     # A[i-1]
    movsd (%r14,%r9,8), %xmm1      # A[i]
    mov %r9, %rax
    add $1, %rax
    movsd (%r14,%rax,8), %xmm2     # A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%rbp,%r9,8)      # Store B[i]
    
    inc %r9
    jmp .update_b_loop
    
.update_b_done:
    # Phase 2: Update A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1 to n-2
    mov $1, %r9         # r9 = i (start from 1)
.update_a_loop:
    mov %r9, %rax
    add $1, %rax        # Check if i+1 < n
    cmp %r13, %rax
    jge .update_a_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r9, %rax
    sub $1, %rax
    movsd (%rbp,%rax,8), %xmm0     # B[i-1]
    movsd (%rbp,%r9,8), %xmm1      # B[i]
    mov %r9, %rax
    add $1, %rax
    movsd (%rbp,%rax,8), %xmm2     # B[i+1]
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r14,%r9,8)      # Store A[i]
    
    inc %r9
    jmp .update_a_loop
    
.update_a_done:
    # Increment timestep counter
    inc %r8
    jmp .tstep_loop
    
.exit:
    # Restore callee-saved registers
    pop %rbp
    pop %r14
    pop %r13
    pop %r12
    ret

.data
.div3:
    .double 0.3333333333333333
