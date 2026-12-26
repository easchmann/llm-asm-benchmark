.section .text
.globl gemver
gemver:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save register arguments
    mov %rdi, %r10        # n
    mov %rsi, %r11        # A
    mov %rdx, %r12        # u1
    mov %rcx, %r13        # v1
    mov %r8, %r14         # u2
    mov %r9, %r15         # v2
    
    # Load stack arguments and allocate local storage
    sub $48, %rsp
    mov 16(%rbp), %rax    # w
    mov 24(%rbp), %rbx    # x
    mov 32(%rbp), %rcx    # y
    mov 40(%rbp), %rdx    # z
    
    mov %rax, (%rsp)      # store w
    mov %rbx, 8(%rsp)     # store x
    mov %rcx, 16(%rsp)    # store y
    mov %rdx, 24(%rsp)    # store z
    movsd %xmm0, 32(%rsp) # store alpha
    movsd %xmm1, 40(%rsp) # store beta
    
    # STEP 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    xor %r8, %r8
.L1_i:
    cmp %r10, %r8
    jge .L2_start
    
    movsd (%r12, %r8, 8), %xmm2  # u1[i]
    movsd (%r14, %r8, 8), %xmm3  # u2[i]
    
    xor %r9, %r9
.L1_j:
    cmp %r10, %r9
    jge .L1_i_next
    
    mov %r8, %rax
    imul %r10, %rax
    add %r9, %rax
    imul $8, %rax
    
    movsd (%r11, %rax), %xmm4
    movsd (%r13, %r9, 8), %xmm5  # v1[j]
    movsd (%r15, %r9, 8), %xmm6  # v2[j]
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm4, (%r11, %rax)
    
    inc %r9
    jmp .L1_j
    
.L1_i_next:
    inc %r8
    jmp .L1_i
    
    # STEP 2: x[i] += beta * sum_j(A[j][i] * y[j])
.L2_start:
    movsd 40(%rsp), %xmm0  # beta
    mov 8(%rsp), %rbx      # x
    mov 16(%rsp), %rcx     # y
    
    xor %r8, %r8
.L2_i:
    cmp %r10, %r8
    jge .L3_start
    
    xorpd %xmm2, %xmm2
    xor %r9, %r9
.L2_j:
    cmp %r10, %r9
    jge .L2_i_next
    
    mov %r9, %rax
    imul %r10, %rax
    add %r8, %rax
    imul $8, %rax
    
    movsd (%r11, %rax), %xmm3
    movsd (%rcx, %r9, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r9
    jmp .L2_j
    
.L2_i_next:
    mulsd %xmm0, %xmm2
    movsd (%rbx, %r8, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %r8, 8)
    
    inc %r8
    jmp .L2_i
    
    # STEP 3: x[i] += z[i]
.L3_start:
    mov 8(%rsp), %rbx
    mov 24(%rsp), %rdx
    
    xor %r8, %r8
.L3:
    cmp %r10, %r8
    jge .L4_start
    
    movsd (%rbx, %r8, 8), %xmm0
    movsd (%rdx, %r8, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %r8, 8)
    
    inc %r8
    jmp .L3
    
    # STEP 4: w[i] += alpha * sum_j(A[i][j] * x[j])
.L4_start:
    movsd 32(%rsp), %xmm0  # alpha
    mov (%rsp), %rax       # w
    mov 8(%rsp), %rbx      # x
    
    xor %r8, %r8
.L4_i:
    cmp %r10, %r8
    jge .L_done
    
    xorpd %xmm2, %xmm2
    xor %r9, %r9
.L4_j:
    cmp %r10, %r9
    jge .L4_i_next
    
    mov %r8, %rcx
    imul %r10, %rcx
    add %r9, %rcx
    imul $8, %rcx
    
    movsd (%r11, %rcx), %xmm3
    movsd (%rbx, %r9, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r9
    jmp .L4_j
    
.L4_i_next:
    mulsd %xmm0, %xmm2
    movsd (%rax, %r8, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax, %r8, 8)
    
    inc %r8
    jmp .L4_i
    
.L_done:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    pop %rbp
    ret
