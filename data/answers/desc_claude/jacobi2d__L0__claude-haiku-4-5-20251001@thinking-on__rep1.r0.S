.globl jacobi2d
jacobi2d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    
    # Early exit checks
    test %rdi, %rdi
    jle .Lexit
    cmp $3, %rsi
    jl .Lexit
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Set up constants
    mov %rdi, %r8       # r8 = tsteps
    mov %rsi, %r9       # r9 = n
    mov %rdx, %r10      # r10 = A
    mov %rcx, %r11      # r11 = B
    
    # Precompute n * 8 for byte offset
    mov %r9, %r14
    imul $8, %r14       # r14 = n * 8
    
    # Precompute n - 1 for boundary checks
    mov %r9, %rsi
    dec %rsi             # rsi = n - 1
    
    # Load constant 0.2
    movsd .Lconstant(%rip), %xmm15
    
    # Time step loop
    xor %r12, %r12      # r12 = t
.Ltime_loop:
    cmp %r8, %r12
    jge .Ltime_end
    
    # First phase: compute B from A
    mov $1, %r13        # r13 = i
.Li_phase1:
    cmp %rsi, %r13
    jge .Li_phase1_end
    
    # r15 = i * n
    mov %r13, %r15
    mov %r13, %rax      # rax = i
    imul %r9            # rax = i * n
    mov %rax, %r15
    
    mov $1, %rbx         # rbx = j
.Lj_phase1:
    cmp %rsi, %rbx
    jge .Lj_phase1_end
    
    # Compute linear index: idx = i*n + j
    mov %r15, %rcx
    add %rbx, %rcx       # rcx = i*n + j
    
    # Compute byte offset: rdx = rcx * 8
    mov %rcx, %rdx
    imul $8, %rdx
    
    # Load 5 elements from A
    movsd (%r10, %rdx), %xmm0            # A[i*n + j]
    movsd -8(%r10, %rdx), %xmm1          # A[i*n + j - 1]
    movsd 8(%r10, %rdx), %xmm2           # A[i*n + j + 1]
    
    mov %rdx, %rax
    add %r14, %rax
    movsd (%r10, %rax), %xmm3            # A[(i+1)*n + j]
    
    mov %rdx, %rax
    sub %r14, %rax
    movsd (%r10, %rax), %xmm4            # A[(i-1)*n + j]
    
    # Sum: xmm0 = sum of 5 elements
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in B[i*n + j]
    movsd %xmm0, (%r11, %rdx)
    
    inc %rbx
    jmp .Lj_phase1
    
.Lj_phase1_end:
    inc %r13
    jmp .Li_phase1
    
.Li_phase1_end:
    # Second phase: compute A from B
    mov $1, %r13        # r13 = i
.Li_phase2:
    cmp %rsi, %r13
    jge .Li_phase2_end
    
    # r15 = i * n
    mov %r13, %r15
    mov %r13, %rax      # rax = i
    imul %r9            # rax = i * n
    mov %rax, %r15
    
    mov $1, %rbx         # rbx = j
.Lj_phase2:
    cmp %rsi, %rbx
    jge .Lj_phase2_end
    
    # Compute linear index: idx = i*n + j
    mov %r15, %rcx
    add %rbx, %rcx       # rcx = i*n + j
    
    # Compute byte offset: rdx = rcx * 8
    mov %rcx, %rdx
    imul $8, %rdx
    
    # Load 5 elements from B
    movsd (%r11, %rdx), %xmm0            # B[i*n + j]
    movsd -8(%r11, %rdx), %xmm1          # B[i*n + j - 1]
    movsd 8(%r11, %rdx), %xmm2           # B[i*n + j + 1]
    
    mov %rdx, %rax
    add %r14, %rax
    movsd (%r11, %rax), %xmm3            # B[(i+1)*n + j]
    
    mov %rdx, %rax
    sub %r14, %rax
    movsd (%r11, %rax), %xmm4            # B[(i-1)*n + j]
    
    # Sum: xmm0 = sum of 5 elements
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store in A[i*n + j]
    movsd %xmm0, (%r10, %rdx)
    
    inc %rbx
    jmp .Lj_phase2
    
.Lj_phase2_end:
    inc %r13
    jmp .Li_phase2
    
.Li_phase2_end:
    inc %r12
    jmp .Ltime_loop
    
.Ltime_end:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Lexit:
    ret

.section .rodata
.Lconstant:
    .double 0.2
