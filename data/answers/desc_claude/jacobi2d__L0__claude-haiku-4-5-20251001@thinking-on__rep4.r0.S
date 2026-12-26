.globl jacobi2d
jacobi2d:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Move arguments to callee-saved registers
    mov %rdi, %r12  # tsteps
    mov %rsi, %r13  # n
    mov %rdx, %r14  # A
    mov %rcx, %r15  # B
    
    # Check if tsteps <= 0
    cmp $0, %r12
    jle .L_end
    
    # Load 0.2 constant
    movsd .LC0(%rip), %xmm15
    
    # Compute n - 1 for loop bound
    mov %r13, %rbx
    dec %rbx         # rbx = n - 1
    
.L_tstep_loop:
    # Phase 1: Read from A, write to B
    mov $1, %r8     # i = 1
    
.L_loop_i_1:
    cmp %rbx, %r8
    jge .L_loop_i_1_done
    
    # Compute base row index: i * n
    mov %r8, %r10
    imul %r13, %r10
    
    mov $1, %r9     # j = 1
    
.L_loop_j_1:
    cmp %rbx, %r9
    jge .L_loop_j_1_done
    
    # Compute element index: i*n + j
    mov %r10, %r11
    add %r9, %r11
    
    # Load A[i*n+j] and sum neighbors
    movsd (%r14, %r11, 8), %xmm0      # A[i*n+j]
    movsd -8(%r14, %r11, 8), %xmm1    # A[i*n+j-1] (left)
    addsd %xmm1, %xmm0
    movsd 8(%r14, %r11, 8), %xmm1     # A[i*n+j+1] (right)
    addsd %xmm1, %xmm0
    
    # A[(i-1)*n+j] = A[i*n+j - n]
    mov %r11, %rax
    sub %r13, %rax
    movsd (%r14, %rax, 8), %xmm1      # A[(i-1)*n+j] (top)
    addsd %xmm1, %xmm0
    
    # A[(i+1)*n+j] = A[i*n+j + n]
    mov %r11, %rax
    add %r13, %rax
    movsd (%r14, %rax, 8), %xmm1      # A[(i+1)*n+j] (bottom)
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 and store in B
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r15, %r11, 8)
    
    inc %r9
    jmp .L_loop_j_1
    
.L_loop_j_1_done:
    inc %r8
    jmp .L_loop_i_1
    
.L_loop_i_1_done:
    
    # Phase 2: Read from B, write to A
    mov $1, %r8     # i = 1
    
.L_loop_i_2:
    cmp %rbx, %r8
    jge .L_loop_i_2_done
    
    # Compute base row index: i * n
    mov %r8, %r10
    imul %r13, %r10
    
    mov $1, %r9     # j = 1
    
.L_loop_j_2:
    cmp %rbx, %r9
    jge .L_loop_j_2_done
    
    # Compute element index: i*n + j
    mov %r10, %r11
    add %r9, %r11
    
    # Load B[i*n+j] and sum neighbors
    movsd (%r15, %r11, 8), %xmm0      # B[i*n+j]
    movsd -8(%r15, %r11, 8), %xmm1    # B[i*n+j-1] (left)
    addsd %xmm1, %xmm0
    movsd 8(%r15, %r11, 8), %xmm1     # B[i*n+j+1] (right)
    addsd %xmm1, %xmm0
    
    # B[(i-1)*n+j] = B[i*n+j - n]
    mov %r11, %rax
    sub %r13, %rax
    movsd (%r15, %rax, 8), %xmm1      # B[(i-1)*n+j] (top)
    addsd %xmm1, %xmm0
    
    # B[(i+1)*n+j] = B[i*n+j + n]
    mov %r11, %rax
    add %r13, %rax
    movsd (%r15, %rax, 8), %xmm1      # B[(i+1)*n+j] (bottom)
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2 and store in A
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r14, %r11, 8)
    
    inc %r9
    jmp .L_loop_j_2
    
.L_loop_j_2_done:
    inc %r8
    jmp .L_loop_i_2
    
.L_loop_i_2_done:
    
    # Decrement tsteps and loop if not done
    dec %r12
    cmp $0, %r12
    jg .L_tstep_loop
    
.L_end:
    # Restore registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.LC0:
    .double 0.2
