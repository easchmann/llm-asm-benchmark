.globl jacobi1d

jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    test %rdi, %rdi      # if tsteps <= 0
    jle .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    # rdx = A
    # rcx = B
    
    xor %r10, %r10       # r10 = timestep counter
    lea -1(%r13), %r11   # r11 = n - 1 (loop upper bound for i)
    
    # Load 3.0 into a register
    movsd .div3(%rip), %xmm7  # xmm7 = 3.0
    
.timestep_loop:
    cmp %r10, %r12
    jle .exit_timesteps
    
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %rbx         # rbx = i, starting at 1
    
.phase1_loop:
    cmp %r11, %rbx       # if i >= n - 1
    jge .phase2_init
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%rdx, %rbx, 8), %xmm0   # A[i-1]
    movsd (%rdx, %rbx, 8), %xmm1     # A[i]
    movsd 8(%rdx, %rbx, 8), %xmm2    # A[i+1]
    
    # Sum
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm7, %xmm0
    
    # Store B[i]
    movsd %xmm0, (%rcx, %rbx, 8)
    
    inc %rbx
    jmp .phase1_loop
    
.phase2_init:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %rbx         # rbx = i, starting at 1
    
.phase2_loop:
    cmp %r11, %rbx       # if i >= n - 1
    jge .next_timestep
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rcx, %rbx, 8), %xmm0   # B[i-1]
    movsd (%rcx, %rbx, 8), %xmm1     # B[i]
    movsd 8(%rcx, %rbx, 8), %xmm2    # B[i+1]
    
    # Sum
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3
    divsd %xmm7, %xmm0
    
    # Store A[i]
    movsd %xmm0, (%rdx, %rbx, 8)
    
    inc %rbx
    jmp .phase2_loop
    
.next_timestep:
    inc %r10
    jmp .timestep_loop
    
.exit_timesteps:
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret

.data
.div3:
    .double 3.0
