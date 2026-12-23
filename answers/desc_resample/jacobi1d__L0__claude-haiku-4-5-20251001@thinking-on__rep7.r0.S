.globl jacobi1d
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    push %r12
    
    # r8 = tsteps
    # r9 = n
    # r10 = A
    # r11 = B
    mov %rdi, %r8
    mov %rsi, %r9
    mov %rdx, %r10
    mov %rcx, %r11
    
    # xmm0 = 3.0
    movsd .Lthree(%rip), %xmm0
    
    # Check tsteps > 0
    test %r8, %r8
    jle .Ldone
    
.Ltstep_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1 to n-2
    
    mov $1, %rax  # i = 1
    mov %r9, %r12
    dec %r12       # r12 = n - 1 (loop limit)
    
.Lphase1_loop:
    cmp %r12, %rax
    jge .Lphase1_done
    
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov %rax, %rcx
    dec %rcx
    movsd (%r10, %rcx, 8), %xmm1  # A[i-1]
    
    movsd (%r10, %rax, 8), %xmm2  # A[i]
    addsd %xmm2, %xmm1
    
    mov %rax, %rcx
    inc %rcx
    movsd (%r10, %rcx, 8), %xmm2  # A[i+1]
    addsd %xmm2, %xmm1
    
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r11, %rax, 8)  # B[i]
    
    inc %rax
    jmp .Lphase1_loop
    
.Lphase1_done:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1 to n-2
    
    mov $1, %rax  # i = 1
    mov %r9, %r12
    dec %r12       # r12 = n - 1 (loop limit)
    
.Lphase2_loop:
    cmp %r12, %rax
    jge .Lphase2_done
    
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov %rax, %rcx
    dec %rcx
    movsd (%r11, %rcx, 8), %xmm1  # B[i-1]
    
    movsd (%r11, %rax, 8), %xmm2  # B[i]
    addsd %xmm2, %xmm1
    
    mov %rax, %rcx
    inc %rcx
    movsd (%r11, %rcx, 8), %xmm2  # B[i+1]
    addsd %xmm2, %xmm1
    
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r10, %rax, 8)  # A[i]
    
    inc %rax
    jmp .Lphase2_loop
    
.Lphase2_done:
    # Next timestep
    dec %r8
    jnz .Ltstep_loop
    
.Ldone:
    pop %r12
    ret

.section .rodata
.Lthree:
    .double 3.0
