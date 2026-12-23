.globl jacobi1d

jacobi1d:
    push %r12
    push %r13
    
    # Precompute 1/3.0
    movsd one(%rip), %xmm2
    movsd three(%rip), %xmm3
    divsd %xmm3, %xmm2         # xmm2 = 1/3
    
    # Save arguments in preserved registers
    # rdi = tsteps -> r13
    # rsi = n -> r12
    # rdx = A (stays in rdx)
    # rcx = B (stays in rcx)
    mov %rsi, %r12
    mov %rdi, %r13
    
    # t loop: r8 = t, iterate from 0 to tsteps-1
    xor %r8, %r8
    lea -1(%r12), %r10         # r10 = n - 1 (loop limit for i)
    
.L_t_loop:
    cmp %r13, %r8              # if t >= tsteps, exit
    jge .L_done
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # Iterate i from 1 to n-2 (while i < n-1)
    mov $1, %r9                # r9 = i = 1
    
.L_i_loop_1:
    cmp %r10, %r9              # if i >= n-1, exit inner loop
    jge .L_i_loop_1_end
    
    # Load A[i-1]
    mov %r9, %rax
    dec %rax
    movsd (%rdx, %rax, 8), %xmm0
    
    # Add A[i]
    movsd (%rdx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1]
    mov %r9, %rax
    inc %rax
    movsd (%rdx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 1/3
    mulsd %xmm2, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .L_i_loop_1

.L_i_loop_1_end:
    
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # Iterate i from 1 to n-2 (while i < n-1)
    mov $1, %r9                # r9 = i = 1
    
.L_i_loop_2:
    cmp %r10, %r9              # if i >= n-1, exit inner loop
    jge .L_i_loop_2_end
    
    # Load B[i-1]
    mov %r9, %rax
    dec %rax
    movsd (%rcx, %rax, 8), %xmm0
    
    # Add B[i]
    movsd (%rcx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1]
    mov %r9, %rax
    inc %rax
    movsd (%rcx, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 1/3
    mulsd %xmm2, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .L_i_loop_2

.L_i_loop_2_end:
    
    inc %r8
    jmp .L_t_loop

.L_done:
    pop %r13
    pop %r12
    ret

.section .rodata
.align 8
three:
    .double 3.0
one:
    .double 1.0
