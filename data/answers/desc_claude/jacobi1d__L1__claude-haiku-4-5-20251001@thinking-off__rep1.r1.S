.globl jacobi1d
.align 16
jacobi1d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Early exit if tsteps <= 0 or n < 3
    cmp $0, %rdi
    jle .L_end
    cmp $3, %rsi
    jl .L_end
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %rbx        # rbx = B
    
    xor %r8, %r8          # r8 = timestep counter
    
.L_tstep_loop:
    cmp %r12, %r8
    jge .L_tstep_done
    
    # First phase: compute B[i] from A
    # for i in 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    
    mov $1, %r9           # i = 1
    lea -1(%r13), %r15    # r15 = n-1 (loop limit)
    
.L_phase1_loop:
    cmp %r15, %r9
    jge .L_phase1_done
    
    # Load A[i-1], A[i], A[i+1]
    mov %r9, %rax
    dec %rax
    movsd (%r14, %rax, 8), %xmm0    # xmm0 = A[i-1]
    
    movsd (%r14, %r9, 8), %xmm1     # xmm1 = A[i]
    
    mov %r9, %rax
    inc %rax
    movsd (%r14, %rax, 8), %xmm2    # xmm2 = A[i+1]
    
    # Compute (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0              # xmm0 = A[i-1] + A[i]
    addsd %xmm2, %xmm0              # xmm0 = A[i-1] + A[i] + A[i+1]
    
    movsd .L_div3(%rip), %xmm1
    divsd %xmm1, %xmm0              # xmm0 = (A[i-1] + A[i] + A[i+1]) / 3
    
    movsd %xmm0, (%rbx, %r9, 8)     # B[i] = result
    
    inc %r9
    jmp .L_phase1_loop
    
.L_phase1_done:
    # Second phase: compute A[i] from B
    # for i in 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    
    mov $1, %r9           # i = 1
    
.L_phase2_loop:
    cmp %r15, %r9
    jge .L_phase2_done
    
    # Load B[i-1], B[i], B[i+1]
    mov %r9, %rax
    dec %rax
    movsd (%rbx, %rax, 8), %xmm0    # xmm0 = B[i-1]
    
    movsd (%rbx, %r9, 8), %xmm1     # xmm1 = B[i]
    
    mov %r9, %rax
    inc %rax
    movsd (%rbx, %rax, 8), %xmm2    # xmm2 = B[i+1]
    
    # Compute (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0              # xmm0 = B[i-1] + B[i]
    addsd %xmm2, %xmm0              # xmm0 = B[i-1] + B[i] + B[i+1]
    
    movsd .L_div3(%rip), %xmm1
    divsd %xmm1, %xmm0              # xmm0 = (B[i-1] + B[i] + B[i+1]) / 3
    
    movsd %xmm0, (%r14, %r9, 8)     # A[i] = result
    
    inc %r9
    jmp .L_phase2_loop
    
.L_phase2_done:
    inc %r8
    jmp .L_tstep_loop
    
.L_tstep_done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.L_end:
    ret

.section .rodata
.align 8
.L_div3:
    .double 3.0
