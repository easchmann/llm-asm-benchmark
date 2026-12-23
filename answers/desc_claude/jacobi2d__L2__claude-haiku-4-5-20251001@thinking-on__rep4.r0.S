.globl jacobi2d
.text
jacobi2d:
    # Arguments (System V AMD64 ABI):
    # rdi: tsteps
    # rsi: n
    # rdx: *A
    # rcx: *B
    
    # Quick exit if tsteps <= 0 or n <= 2
    cmp $0, %rdi
    jle .Lreturn
    cmp $2, %rsi
    jle .Lreturn
    
    # Save non-volatile registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments in non-volatile registers
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    
    # Precompute n-1
    mov %r13, %rbx
    dec %rbx            # rbx = n - 1
    
    # Load constant 0.2
    movsd .L0_2(%rip), %xmm15
    
.Ltstep_loop:
    # === Phase 1: Compute B from A ===
    # for i from 1 to n-2:
    #   for j from 1 to n-2:
    #     B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    
    mov $1, %r8         # i = 1
.Li_loop_B:
    cmp %rbx, %r8
    jge .Li_loop_B_end
    
    mov $1, %r9         # j = 1
.Lj_loop_B:
    cmp %rbx, %r9
    jge .Lj_loop_B_end
    
    # Calculate linear index: idx = i*n + j
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax       # rax = i*n + j
    
    # Load center: A[i,j]
    movsd (%r14, %rax, 8), %xmm0
    
    # Add left: A[i,j-1]
    movsd -8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add right: A[i,j+1]
    movsd 8(%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add bottom: A[i+1,j] = A[(i+1)*n+j]
    mov %rax, %r10
    add %r13, %r10
    movsd (%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add top: A[i-1,j] = A[(i-1)*n+j]
    mov %rax, %r10
    sub %r13, %r10
    movsd (%r14, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store to B[i,j]
    movsd %xmm0, (%r15, %rax, 8)
    
    # j++
    inc %r9
    jmp .Lj_loop_B
    
.Lj_loop_B_end:
    # i++
    inc %r8
    jmp .Li_loop_B
    
.Li_loop_B_end:
    
    # === Phase 2: Compute A from B ===
    # for i from 1 to n-2:
    #   for j from 1 to n-2:
    #     A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
    
    mov $1, %r8         # i = 1
.Li_loop_A:
    cmp %rbx, %r8
    jge .Li_loop_A_end
    
    mov $1, %r9         # j = 1
.Lj_loop_A:
    cmp %rbx, %r9
    jge .Lj_loop_A_end
    
    # Calculate linear index: idx = i*n + j
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax       # rax = i*n + j
    
    # Load center: B[i,j]
    movsd (%r15, %rax, 8), %xmm0
    
    # Add left: B[i,j-1]
    movsd -8(%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add right: B[i,j+1]
    movsd 8(%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add bottom: B[i+1,j] = B[(i+1)*n+j]
    mov %rax, %r10
    add %r13, %r10
    movsd (%r15, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add top: B[i-1,j] = B[(i-1)*n+j]
    mov %rax, %r10
    sub %r13, %r10
    movsd (%r15, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm15, %xmm0
    
    # Store to A[i,j]
    movsd %xmm0, (%r14, %rax, 8)
    
    # j++
    inc %r9
    jmp .Lj_loop_A
    
.Lj_loop_A_end:
    # i++
    inc %r8
    jmp .Li_loop_A
    
.Li_loop_A_end:
    
    # tsteps--
    dec %r12
    jnz .Ltstep_loop
    
.Lreturn:
    # Restore non-volatile registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.L0_2:
    .double 0.2
