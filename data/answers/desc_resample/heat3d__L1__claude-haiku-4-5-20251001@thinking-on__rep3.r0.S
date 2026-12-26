.section .rodata
.align 8
const_0p125:
    .double 0.125

.text
.globl heat3d
.type heat3d, @function

heat3d:
    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Store arguments and precomputed values on stack
    mov %rdi, -8(%rbp)      # tsteps
    mov %rsi, -16(%rbp)     # n
    mov %rdx, -24(%rbp)     # A
    mov %rcx, -32(%rbp)     # B
    
    # Compute and store n*n
    mov %rsi, %rax
    imul %rsi, %rax
    mov %rax, -40(%rbp)     # n*n
    
    # Check if tsteps <= 0
    test %rdi, %rdi
    jle .L_exit
    
    xor %r8, %r8            # r8 = tstep counter
    
.L_tstep_loop:
    cmp %r8, -8(%rbp)
    jge .L_exit
    
    # ========== Phase 1: B = f(A) ==========
    mov $1, %r9             # r9 = i = 1
    
.L_p1_i_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx            # rcx = n - 2
    cmp %rcx, %r9           # if i > n-2
    jg .L_p1_i_done
    
    mov $1, %r10            # r10 = j = 1
    
.L_p1_j_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx
    cmp %rcx, %r10
    jg .L_p1_j_done
    
    mov $1, %r11            # r11 = k = 1
    
.L_p1_k_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx
    cmp %rcx, %r11
    jg .L_p1_k_done
    
    # Calculate index = (i*n + j)*n + k
    mov %r9, %rax
    mov -16(%rbp), %rcx
    imul %rcx, %rax         # i*n
    add %r10, %rax          # i*n + j
    imul %rcx, %rax         # (i*n+j)*n
    add %r11, %rax          # center index
    mov %rax, %r12
    
    mov -24(%rbp), %r13     # r13 = A pointer
    mov -40(%rbp), %r14     # r14 = n*n
    
    # Load center and 6 neighbors from A
    movsd (%r13, %r12, 8), %xmm0   # A[center]
    
    mov %r12, %rax
    sub %r14, %rax
    movsd (%r13, %rax, 8), %xmm1   # A[i-1][j][k]
    
    mov %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2   # A[i+1][j][k]
    
    mov %r12, %rax
    mov -16(%rbp), %rcx
    sub %rcx, %rax
    movsd (%r13, %rax, 8), %xmm3   # A[i][j-1][k]
    
    mov %r12, %rax
    mov -16(%rbp), %rcx
    add %rcx, %rax
    movsd (%r13, %rax, 8), %xmm4   # A[i][j+1][k]
    
    mov %r12, %rax
    sub $1, %rax
    movsd (%r13, %rax, 8), %xmm5   # A[i][j][k-1]
    
    mov %r12, %rax
    add $1, %rax
    movsd (%r13, %rax, 8), %xmm6   # A[i][j][k+1]
    
    # Compute (A[i+1] + A[i-1] - 2*A[center])
    movsd %xmm2, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7
    
    # Compute (A[j+1] + A[j-1] - 2*A[center])
    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    # Compute (A[k+1] + A[k-1] - 2*A[center])
    movsd %xmm6, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    # Multiply sum by 0.125
    movsd const_0p125(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    # Result = A[center] + 0.125 * sum
    addsd %xmm7, %xmm0
    
    # Store to B[center]
    mov -32(%rbp), %r13     # r13 = B pointer
    movsd %xmm0, (%r13, %r12, 8)
    
    inc %r11
    jmp .L_p1_k_loop
    
.L_p1_k_done:
    inc %r10
    jmp .L_p1_j_loop
    
.L_p1_j_done:
    inc %r9
    jmp .L_p1_i_loop
    
.L_p1_i_done:
    
    # ========== Phase 2: A = f(B) ==========
    mov $1, %r9             # r9 = i = 1
    
.L_p2_i_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx
    cmp %rcx, %r9
    jg .L_p2_i_done
    
    mov $1, %r10            # r10 = j = 1
    
.L_p2_j_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx
    cmp %rcx, %r10
    jg .L_p2_j_done
    
    mov $1, %r11            # r11 = k = 1
    
.L_p2_k_loop:
    mov -16(%rbp), %rax
    mov %rax, %rcx
    sub $2, %rcx
    cmp %rcx, %r11
    jg .L_p2_k_done
    
    # Calculate index
    mov %r9, %rax
    mov -16(%rbp), %rcx
    imul %rcx, %rax
    add %r10, %rax
    imul %rcx, %rax
    add %r11, %rax
    mov %rax, %r12
    
    mov -32(%rbp), %r13     # r13 = B pointer
    mov -40(%rbp), %r14     # r14 = n*n
    
    # Load center and neighbors from B
    movsd (%r13, %r12, 8), %xmm0
    
    mov %r12, %rax
    sub %r14, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    mov %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    mov %r12, %rax
    mov -16(%rbp), %rcx
    sub %rcx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mov %r12, %rax
    mov -16(%rbp), %rcx
    add %rcx, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    mov %r12, %rax
    sub $1, %rax
    movsd (%r13, %rax, 8), %xmm5
    
    mov %r12, %rax
    add $1, %rax
    movsd (%r13, %rax, 8), %xmm6
    
    # Same computation as Phase 1
    movsd %xmm2, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8
    subsd %xmm8, %xmm7
    
    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    movsd %xmm6, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm0, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    
    movsd const_0p125(%rip), %xmm8
    mulsd %xmm8, %xmm7
    
    addsd %xmm7, %xmm0
    
    # Store to A[center]
    mov -24(%rbp), %r13     # r13 = A pointer
    movsd %xmm0, (%r13, %r12, 8)
    
    inc %r11
    jmp .L_p2_k_loop
    
.L_p2_k_done:
    inc %r10
    jmp .L_p2_j_loop
    
.L_p2_j_done:
    inc %r9
    jmp .L_p2_i_loop
    
.L_p2_i_done:
    
    inc %r8
    jmp .L_tstep_loop
    
.L_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
