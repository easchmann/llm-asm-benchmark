.globl jacobi1d
jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Validate inputs
    test %rdi, %rdi
    jle .Lend
    cmp $3, %rsi
    jl .Lend
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    mov %rcx, %rbx       # rbx = B
    
    # Pre-load constant 3.0
    movsd .Lthree(%rip), %xmm15
    
    # Compute n - 1
    mov %r13, %r10
    dec %r10             # r10 = n - 1
    
    xor %r11, %r11       # t = 0
    
.Ltime_loop:
    cmp %r12, %r11
    jge .Ltime_end
    
    # First phase: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %rax         # i = 1
    
.Lfirst_phase:
    cmp %r10, %rax
    jge .Lfirst_phase_end
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r14, %rax, 8), %xmm0   # A[i-1]
    movsd (%r14, %rax, 8), %xmm1     # A[i]
    movsd 8(%r14, %rax, 8), %xmm2    # A[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    divsd %xmm15, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rbx, %rax, 8)
    
    inc %rax
    jmp .Lfirst_phase
    
.Lfirst_phase_end:
    
    # Second phase: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %rax         # i = 1
    
.Lsecond_phase:
    cmp %r10, %rax
    jge .Lsecond_phase_end
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%rbx, %rax, 8), %xmm0   # B[i-1]
    movsd (%rbx, %rax, 8), %xmm1     # B[i]
    movsd 8(%rbx, %rax, 8), %xmm2    # B[i+1]
    
    # Sum them
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    
    # Divide by 3.0
    divsd %xmm15, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %rax
    jmp .Lsecond_phase
    
.Lsecond_phase_end:
    
    inc %r11
    jmp .Ltime_loop
    
.Ltime_end:
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.Lend:
    ret

.section .rodata
.align 8
.Lthree:
    .double 3.0
