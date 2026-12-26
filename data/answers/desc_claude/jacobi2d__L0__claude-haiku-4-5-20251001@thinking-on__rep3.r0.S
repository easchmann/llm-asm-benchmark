.globl jacobi2d
.text
jacobi2d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = B (pointer to double array)
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .Lret
    
    # Check if n < 3
    cmp $3, %rsi
    jl .Lret
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters in registers
    mov %rsi, %r12          # r12 = n
    mov %rdi, %r13          # r13 = tsteps counter
    
    # Load constant 0.2 via RIP-relative addressing
    movsd .Lconstant_0_2(%rip), %xmm7
    
    # Outer loop: iterate over timesteps
.Ltstep_loop:
    test %r13, %r13
    jz .Ltstep_done
    
    # ===== Pass 1: Compute B from A =====
    mov $1, %r14            # i = 1
.Li_loop_1:
    mov %r12, %rax
    dec %rax                # rax = n - 1
    cmp %rax, %r14
    jge .Li_loop_1_end
    
    mov $1, %r15            # j = 1
.Lj_loop_1:
    cmp %rax, %r15
    jge .Lj_loop_1_end
    
    # Calculate linear index: idx = i*n + j
    mov %r14, %r8
    imul %r12, %r8
    add %r15, %r8
    
    # Load 5-point stencil from A
    movsd (%rdx, %r8, 8), %xmm0      # A[i,j] - center
    movsd -8(%rdx, %r8, 8), %xmm1    # A[i,j-1] - left
    movsd 8(%rdx, %r8, 8), %xmm2     # A[i,j+1] - right
    
    mov %r8, %r9
    add %r12, %r9
    movsd (%rdx, %r9, 8), %xmm3      # A[i+1,j] - down
    
    mov %r8, %r9
    sub %r12, %r9
    movsd (%rdx, %r9, 8), %xmm4      # A[i-1,j] - up
    
    # Sum all five values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store result in B[i,j]
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r15
    jmp .Lj_loop_1

.Lj_loop_1_end:
    inc %r14
    jmp .Li_loop_1

.Li_loop_1_end:
    
    # ===== Pass 2: Compute A from B =====
    mov $1, %r14            # i = 1
.Li_loop_2:
    mov %r12, %rax
    dec %rax                # rax = n - 1
    cmp %rax, %r14
    jge .Li_loop_2_end
    
    mov $1, %r15            # j = 1
.Lj_loop_2:
    cmp %rax, %r15
    jge .Lj_loop_2_end
    
    # Calculate linear index: idx = i*n + j
    mov %r14, %r8
    imul %r12, %r8
    add %r15, %r8
    
    # Load 5-point stencil from B
    movsd (%rcx, %r8, 8), %xmm0      # B[i,j] - center
    movsd -8(%rcx, %r8, 8), %xmm1    # B[i,j-1] - left
    movsd 8(%rcx, %r8, 8), %xmm2     # B[i,j+1] - right
    
    mov %r8, %r9
    add %r12, %r9
    movsd (%rcx, %r9, 8), %xmm3      # B[i+1,j] - down
    
    mov %r8, %r9
    sub %r12, %r9
    movsd (%rcx, %r9, 8), %xmm4      # B[i-1,j] - up
    
    # Sum all five values
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    # Multiply by 0.2
    mulsd %xmm7, %xmm0
    
    # Store result in A[i,j]
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc %r15
    jmp .Lj_loop_2

.Lj_loop_2_end:
    inc %r14
    jmp .Li_loop_2

.Li_loop_2_end:
    
    # Decrement timestep counter and continue
    dec %r13
    jmp .Ltstep_loop

.Ltstep_done:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lret:
    ret

.data
.align 8
.Lconstant_0_2:
    .double 0.2
