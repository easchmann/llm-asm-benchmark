.globl jacobi1d
.text
jacobi1d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    # rcx already contains B
    
    # Prepare constant for division: 3.0
    movl $3, %eax
    cvtsi2sd %eax, %xmm7  # xmm7 = 3.0
    
    # Precompute loop bound: n - 1
    lea -1(%r13), %r8
    
.Ltime_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for 1 <= i <= n-2
    mov $1, %rbx
    
.Lb_loop:
    cmp %r8, %rbx
    jge .La_phase
    
    # Compute sum of three neighbors
    movsd -8(%r14, %rbx, 8), %xmm0  # Load A[i-1]
    addsd 0(%r14, %rbx, 8), %xmm0   # Add A[i]
    addsd 8(%r14, %rbx, 8), %xmm0   # Add A[i+1]
    
    # Divide by 3.0 and store
    divsd %xmm7, %xmm0
    movsd %xmm0, 0(%rcx, %rbx, 8)   # Store to B[i]
    
    inc %rbx
    jmp .Lb_loop
    
.La_phase:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for 1 <= i <= n-2
    mov $1, %rbx
    
.La_loop:
    cmp %r8, %rbx
    jge .Ltime_step_done
    
    # Compute sum of three neighbors
    movsd -8(%rcx, %rbx, 8), %xmm0  # Load B[i-1]
    addsd 0(%rcx, %rbx, 8), %xmm0   # Add B[i]
    addsd 8(%rcx, %rbx, 8), %xmm0   # Add B[i+1]
    
    # Divide by 3.0 and store
    divsd %xmm7, %xmm0
    movsd %xmm0, 0(%r14, %rbx, 8)   # Store to A[i]
    
    inc %rbx
    jmp .La_loop
    
.Ltime_step_done:
    dec %r12
    jg .Ltime_loop
    
    # Restore callee-saved registers and return
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
