.globl heat3d
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments in callee-saved registers
    mov %rdi, %r12  # tsteps
    mov %rsi, %r13  # n
    mov %rdx, %r14  # A
    mov %rcx, %r15  # B
    
    # Load constants
    movsd .LC0(%rip), %xmm0  # 0.125
    movsd .LC1(%rip), %xmm1  # 0.25
    
    xor %r8, %r8    # t = 0
    
.L_t_loop:
    cmp %r12, %r8
    jge .L_t_loop_end
    
    # Phase 1: Update B from A
    mov $1, %r9
.L_i_loop_1:
    lea -1(%r13), %rax  # rax = n-1
    cmp %rax, %r9
    jge .L_i_loop_1_end
    
    mov $1, %r10
.L_j_loop_1:
    cmp %rax, %r10
    jge .L_j_loop_1_end
    
    mov $1, %r11
.L_k_loop_1:
    cmp %rax, %r11
    jge .L_k_loop_1_end
    
    # Calculate linear index: (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    # Compute n*n
    mov %r13, %rcx
    imul %r13, %rcx
    
    # Load center value A[i,j,k]
    movsd (%r14, %rbx, 8), %xmm2
    
    # Load A[i+1,j,k] (offset: n*n)
    mov %rbx, %rsi
    add %rcx, %rsi
    movsd (%r14, %rsi, 8), %xmm3
    
    # Load A[i-1,j,k] (offset: -n*n)
    mov %rbx, %rsi
    sub %rcx, %rsi
    movsd (%r14, %rsi, 8), %xmm4
    
    # Load A[i,j+1,k] (offset: n)
    mov %rbx, %rsi
    add %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm5
    
    # Load A[i,j-1,k] (offset: -n)
    mov %rbx, %rsi
    sub %r13, %rsi
    movsd (%r14, %rsi, 8), %xmm6
    
    # Load A[i,j,k+1] (offset: 1)
    mov %rbx, %rsi
    add $1, %rsi
    movsd (%r14, %rsi, 8), %xmm7
    
    # Load A[i,j,k-1] (offset: -1)
    mov %rbx, %rsi
    sub $1, %rsi
    movsd (%r14, %rsi, 8), %xmm8
    
    # Sum all neighbors
    addsd %xmm4, %xmm3    # (i+1) + (i-1)
    addsd %xmm6, %xmm5    # (j+1) + (j-1)
    addsd %xmm8, %xmm7    # (k+1) + (k-1)
    addsd %xmm5, %xmm3    # add j neighbors
    addsd %xmm7, %xmm3    # add k neighbors (now has sum)
    
    # Compute: result = 0.125*sum + 0.25*center
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    
    # Store in B[i,j,k]
    movsd %xmm3, (%r15, %rbx, 8)
    
    inc %r11
    jmp .L_k_loop_1
    
.L_k_loop_1_end:
    inc %r10
    jmp .L_j_loop_1
    
.L_j_loop_1_end:
    inc %r9
    jmp .L_i_loop_1
    
.L_i_loop_1_end:
    
    # Phase 2: Update A from B
    mov $1, %r9
.L_i_loop_2:
    lea -1(%r13), %rax
    cmp %rax, %r9
    jge .L_i_loop_2_end
    
    mov $1, %r10
.L_j_loop_2:
    cmp %rax, %r10
    jge .L_j_loop_2_end
    
    mov $1, %r11
.L_k_loop_2:
    cmp %rax, %r11
    jge .L_k_loop_2_end
    
    # Calculate linear index
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    # Compute n*n
    mov %r13, %rcx
    imul %r13, %rcx
    
    # Load center value B[i,j,k]
    movsd (%r15, %rbx, 8), %xmm2
    
    # Load neighbors from B
    mov %rbx, %rsi
    add %rcx, %rsi
    movsd (%r15, %rsi, 8), %xmm3
    
    mov %rbx, %rsi
    sub %rcx, %rsi
    movsd (%r15, %rsi, 8), %xmm4
    
    mov %rbx, %rsi
    add %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm5
    
    mov %rbx, %rsi
    sub %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm6
    
    mov %rbx, %rsi
    add $1, %rsi
    movsd (%r15, %rsi, 8), %xmm7
    
    mov %rbx, %rsi
    sub $1, %rsi
    movsd (%r15, %rsi, 8), %xmm8
    
    # Sum all neighbors
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm8, %xmm7
    addsd %xmm5, %xmm3
    addsd %xmm7, %xmm3
    
    # Compute result
    mulsd %xmm0, %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    
    # Store in A[i,j,k]
    movsd %xmm3, (%r14, %rbx, 8)
    
    inc %r11
    jmp .L_k_loop_2
    
.L_k_loop_2_end:
    inc %r10
    jmp .L_j_loop_2
    
.L_j_loop_2_end:
    inc %r9
    jmp .L_i_loop_2
    
.L_i_loop_2_end:
    
    inc %r8
    jmp .L_t_loop
    
.L_t_loop_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC0:
    .double 0.125
.LC1:
    .double 0.25
