.globl jacobi2d

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12  # tsteps
    mov %rsi, %r13  # n
    mov %rdx, %r14  # A
    mov %rcx, %r15  # B
    
    # Check if tsteps is 0
    test %r12, %r12
    jz .done
    
    # Check if n < 3
    cmp $3, %r13
    jl .done
    
    # Main timestep loop
    xor %rbx, %rbx  # timestep counter
    
.timestep_loop:
    cmp %rbx, %r12
    jle .done
    
    # Update B from A
    mov $1, %r8     # i = 1
    
.loop_b_i:
    lea -1(%r13), %r11  # r11 = n-1
    cmp %r11, %r8
    jge .loop_b_done
    
    # i*n is in r9
    mov %r8, %r9
    imul %r13, %r9
    
    mov $1, %r10    # j = 1
    
.loop_b_j:
    lea -1(%r13), %r11  # r11 = n-1
    cmp %r11, %r10
    jge .loop_b_i_next
    
    # Calculate index: i*n + j
    mov %r9, %rax
    add %r10, %rax
    
    # Load A[i][j]
    movsd (%r14, %rax, 8), %xmm0
    
    # Load A[i-1][j] (row above, same column)
    mov %r9, %rax
    sub %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i+1][j] (row below, same column)
    mov %r9, %rax
    add %r13, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i][j-1] (same row, column to the left)
    mov %r9, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load A[i][j+1] (same row, column to the right)
    mov %r9, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r14, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .const_0_2(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    # Store to B[i*n + j]
    mov %r9, %rax
    add %r10, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
    inc %r10
    jmp .loop_b_j
    
.loop_b_i_next:
    inc %r8
    jmp .loop_b_i
    
.loop_b_done:
    
    # Update A from B
    mov $1, %r8     # i = 1
    
.loop_a_i:
    lea -1(%r13), %r11  # r11 = n-1
    cmp %r11, %r8
    jge .loop_a_done
    
    # i*n is in r9
    mov %r8, %r9
    imul %r13, %r9
    
    mov $1, %r10    # j = 1
    
.loop_a_j:
    lea -1(%r13), %r11  # r11 = n-1
    cmp %r11, %r10
    jge .loop_a_i_next
    
    # Calculate index: i*n + j
    mov %r9, %rax
    add %r10, %rax
    
    # Load B[i][j]
    movsd (%r15, %rax, 8), %xmm0
    
    # Load B[i-1][j]
    mov %r9, %rax
    sub %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i+1][j]
    mov %r9, %rax
    add %r13, %rax
    add %r10, %rax
    movsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i][j-1]
    mov %r9, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Load B[i][j+1]
    mov %r9, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r15, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 0.2
    movsd .const_0_2(%rip), %xmm2
    mulsd %xmm2, %xmm0
    
    # Store to A[i*n + j]
    mov %r9, %rax
    add %r10, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    inc %r10
    jmp .loop_a_j
    
.loop_a_i_next:
    inc %r8
    jmp .loop_a_i
    
.loop_a_done:
    inc %rbx
    jmp .timestep_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.const_0_2:
    .double 0.2
