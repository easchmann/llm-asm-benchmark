.text
.globl gemver

gemver:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Allocate space for saving alpha and beta
    subq $16, %rsp
    movsd %xmm0, (%rsp)        # alpha
    movsd %xmm1, 8(%rsp)       # beta
    
    # Load stack parameters
    movq 16(%rbp), %r10        # w
    movq 24(%rbp), %r11        # x
    movq 32(%rbp), %r12        # y
    movq 40(%rbp), %r13        # z
    
    # Phase 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq %r14, %r14            # i = 0
.loop1_i:
    cmpq %rdi, %r14
    jge .end_loop1_i
    
    xorq %r15, %r15            # j = 0
.loop1_j:
    cmpq %rdi, %r15
    jge .end_loop1_j
    
    movq %r14, %rax
    imulq %rdi, %rax           # i*n
    addq %r15, %rax            # i*n + j
    
    movsd (%rsi, %rax, 8), %xmm2
    movsd (%rdx, %r14, 8), %xmm3
    movsd (%rcx, %r15, 8), %xmm4
    mulsd %xmm4, %xmm3
    movsd (%r8, %r14, 8), %xmm4
    movsd (%r9, %r15, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
    incq %r15
    jmp .loop1_j
.end_loop1_j:
    incq %r14
    jmp .loop1_i
.end_loop1_i:
    
    # Phase 2: x[i] += beta * sum_j(A[j*n + i] * y[j])
    xorq %r14, %r14            # i = 0
.loop2_i:
    cmpq %rdi, %r14
    jge .end_loop2_i
    
    movsd (%r11, %r14, 8), %xmm2
    pxor %xmm3, %xmm3
    
    xorq %r15, %r15            # j = 0
.loop2_j:
    cmpq %rdi, %r15
    jge .end_loop2_j
    
    movq %r15, %rax
    imulq %rdi, %rax           # j*n
    addq %r14, %rax            # j*n + i
    
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%r12, %r15, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r15
    jmp .loop2_j
.end_loop2_j:
    
    movsd 8(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11, %r14, 8)
    
    incq %r14
    jmp .loop2_i
.end_loop2_i:
    
    # Phase 3: x[i] += z[i]
    xorq %r14, %r14            # i = 0
.loop3_i:
    cmpq %rdi, %r14
    jge .end_loop3_i
    
    movsd (%r11, %r14, 8), %xmm2
    movsd (%r13, %r14, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11, %r14, 8)
    
    incq %r14
    jmp .loop3_i
.end_loop3_i:
    
    # Phase 4: w[i] += alpha * sum_j(A[i*n + j] * x[j])
    xorq %r14, %r14            # i = 0
.loop4_i:
    cmpq %rdi, %r14
    jge .end_loop4_i
    
    movsd (%r10, %r14, 8), %xmm2
    pxor %xmm3, %xmm3
    
    xorq %r15, %r15            # j = 0
.loop4_j:
    cmpq %rdi, %r15
    jge .end_loop4_j
    
    movq %r14, %rax
    imulq %rdi, %rax           # i*n
    addq %r15, %rax            # i*n + j
    
    movsd (%rsi, %rax, 8), %xmm4
    movsd (%r11, %r15, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    incq %r15
    jmp .loop4_j
.end_loop4_j:
    
    movsd (%rsp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10, %r14, 8)
    
    incq %r14
    jmp .loop4_i
.end_loop4_i:
    
    # Restore and return
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
