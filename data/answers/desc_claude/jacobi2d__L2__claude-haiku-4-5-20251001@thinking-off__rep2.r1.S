.globl jacobi2d
.text
jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if tsteps <= 0 or n <= 2
    test %rdi, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone
    
    # r12 = tsteps
    # r13 = n
    # r14 = A (pointer)
    # r15 = B (pointer)
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Main timestep loop
.Ltstep_loop:
    # For each timestep, we alternate between updating B from A, then A from B
    
    # Phase 1: Update B from A
    # Loop over i from 1 to n-2 (inclusive)
    mov $1, %rbx          # i = 1
    
.Lphase1_i_loop:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %rax, %rbx
    jge .Lphase1_done
    
    # Loop over j from 1 to n-2 (inclusive)
    mov $1, %r8           # j = 1
    
.Lphase1_j_loop:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %rax, %r8
    jge .Lphase1_i_next
    
    # Compute B[i*n + j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[i+1*n+j] + A[i-1*n+j])
    
    # Calculate base index i*n
    mov %rbx, %rax
    imul %r13, %rax       # rax = i*n
    
    # A[i*n + j]
    mov %rax, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm0
    
    # A[i*n + j-1]
    mov %rax, %r9
    add %r8, %r9
    sub $1, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i*n + j+1]
    mov %rax, %r9
    add %r8, %r9
    add $1, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i+1*n + j]
    mov %rbx, %r9
    add $1, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # A[i-1*n + j]
    mov %rbx, %r9
    sub $1, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r14,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .Lcoeff(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    # Store in B[i*n + j]
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd %xmm0, (%r15,%r9,8)
    
    inc %r8
    jmp .Lphase1_j_loop
    
.Lphase1_i_next:
    inc %rbx
    jmp .Lphase1_i_loop
    
.Lphase1_done:
    
    # Phase 2: Update A from B
    mov $1, %rbx          # i = 1
    
.Lphase2_i_loop:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %rax, %rbx
    jge .Lphase2_done
    
    # Loop over j from 1 to n-2 (inclusive)
    mov $1, %r8           # j = 1
    
.Lphase2_j_loop:
    mov %r13, %rax
    sub $1, %rax          # rax = n-1
    cmp %rax, %r8
    jge .Lphase2_i_next
    
    # Compute A[i*n + j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[i+1*n+j] + B[i-1*n+j])
    
    # Calculate base index i*n
    mov %rbx, %rax
    imul %r13, %rax       # rax = i*n
    
    # B[i*n + j]
    mov %rax, %r9
    add %r8, %r9
    movsd (%r15,%r9,8), %xmm0
    
    # B[i*n + j-1]
    mov %rax, %r9
    add %r8, %r9
    sub $1, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i*n + j+1]
    mov %rax, %r9
    add %r8, %r9
    add $1, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i+1*n + j]
    mov %rbx, %r9
    add $1, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # B[i-1*n + j]
    mov %rbx, %r9
    sub $1, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd (%r15,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .Lcoeff(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    # Store in A[i*n + j]
    mov %rbx, %r9
    imul %r13, %r9
    add %r8, %r9
    movsd %xmm0, (%r14,%r9,8)
    
    inc %r8
    jmp .Lphase2_j_loop
    
.Lphase2_i_next:
    inc %rbx
    jmp .Lphase2_i_loop
    
.Lphase2_done:
    
    # Decrement tsteps and continue loop
    dec %r12
    jnz .Ltstep_loop
    
.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.Lcoeff:
    .double 0.2
