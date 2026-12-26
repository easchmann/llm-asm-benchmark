.globl jacobi1d
jacobi1d:
    # Arguments:
    # rdi = tsteps
    # rsi = n  
    # rdx = A
    # rcx = B
    
    test %rdi, %rdi
    jle .done
    
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12       # r12 = tsteps
    mov %rsi, %r13       # r13 = n
    mov %rdx, %r14       # r14 = A
    lea -2(%r13), %r10   # r10 = n - 2 (loop limit)
    movsd .div3(%rip), %xmm7  # xmm7 = 3.0
    
.timestep_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for 1 <= i <= n-2
    mov $1, %rbx
.b_loop:
    cmp %rbx, %r10
    jl .b_loop_end
    
    movsd -8(%r14, %rbx, 8), %xmm0  # A[i-1]
    movsd (%r14, %rbx, 8), %xmm1    # A[i]
    addsd %xmm1, %xmm0
    movsd 8(%r14, %rbx, 8), %xmm1   # A[i+1]
    addsd %xmm1, %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, (%rcx, %rbx, 8)    # B[i]
    
    inc %rbx
    jmp .b_loop
    
.b_loop_end:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for 1 <= i <= n-2
    mov $1, %rbx
.a_loop:
    cmp %rbx, %r10
    jl .a_loop_end
    
    movsd -8(%rcx, %rbx, 8), %xmm0  # B[i-1]
    movsd (%rcx, %rbx, 8), %xmm1    # B[i]
    addsd %xmm1, %xmm0
    movsd 8(%rcx, %rbx, 8), %xmm1   # B[i+1]
    addsd %xmm1, %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, (%r14, %rbx, 8)    # A[i]
    
    inc %rbx
    jmp .a_loop
    
.a_loop_end:
    dec %r12
    jnz .timestep_loop
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.done:
    ret

.section .rodata
.align 8
.div3:
    .double 3.0
