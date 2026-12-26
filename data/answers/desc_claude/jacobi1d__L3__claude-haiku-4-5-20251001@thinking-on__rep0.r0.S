.globl jacobi1d
jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A pointer
    mov %rcx, %r15      # r15 = B pointer
    
    cmp $1, %r12
    jl .done
    
    cmp $3, %r13
    jl .done
    
    # Load constant 3.0
    movsd three(%rip), %xmm15
    
    # r11 = n - 1 (upper bound for loop)
    lea -1(%r13), %r11
    
.tstep_loop:
    # Update B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i in [1, n-2]
    mov $1, %r8
.b_loop:
    cmp %r11, %r8
    jge .a_update
    
    movsd -8(%r14,%r8,8), %xmm0   # A[i-1]
    movsd (%r14,%r8,8), %xmm1     # A[i]
    addsd %xmm1, %xmm0
    movsd 8(%r14,%r8,8), %xmm1    # A[i+1]
    addsd %xmm1, %xmm0
    
    divsd %xmm15, %xmm0
    movsd %xmm0, (%r15,%r8,8)     # B[i]
    
    inc %r8
    jmp .b_loop
    
.a_update:
    # Update A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i in [1, n-2]
    mov $1, %r8
.a_loop:
    cmp %r11, %r8
    jge .tstep_check
    
    movsd -8(%r15,%r8,8), %xmm0   # B[i-1]
    movsd (%r15,%r8,8), %xmm1     # B[i]
    addsd %xmm1, %xmm0
    movsd 8(%r15,%r8,8), %xmm1    # B[i+1]
    addsd %xmm1, %xmm0
    
    divsd %xmm15, %xmm0
    movsd %xmm0, (%r14,%r8,8)     # A[i]
    
    inc %r8
    jmp .a_loop
    
.tstep_check:
    dec %r12
    jnz .tstep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.data
.align 8
three:
    .double 3.0
