.section .text
.globl gemver

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    
    # Local variables (relative to %rsp):
    # 0(%rsp): alpha
    # 8(%rsp): beta
    
    # Load stack arguments
    movq 16(%rbp), %r10   # w
    movq 24(%rbp), %r11   # x
    movq 32(%rbp), %r12   # y
    movq 40(%rbp), %r13   # z
    
    # Store alpha and beta on stack
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xorq %r14, %r14        # i = 0
    
.step1_i:
    cmpq %r14, %rdi
    jge .step1_done
    
    movq %r14, %rax
    salq $3, %rax
    movsd (%rdx, %rax, 1), %xmm2  # u1[i]
    movsd (%r8, %rax, 1), %xmm3   # u2[i]
    
    xorq %r15, %r15        # j = 0
    
.step1_j:
    cmpq %r15, %rdi
    jge .step1_i_next
    
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    salq $3, %rax
    
    movsd (%rsi, %rax, 1), %xmm4
    
    movq %r15, %rbx
    salq $3, %rbx
    movsd (%rcx, %rbx, 1), %xmm5
    movsd (%r9, %rbx, 1), %xmm6
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    salq $3, %rax
    movsd %xmm4, (%rsi, %rax, 1)
    
    incq %r15
    jmp .step1_j
    
.step1_i_next:
    incq %r14
    jmp .step1_i
    
.step1_done:
    # Step 2: x = x + beta * A^T * y + z
    xorq %r14, %r14
    
.step2:
    cmpq %r14, %rdi
    jge .step2_done
    
    movq %r14, %rax
    salq $3, %rax
    
    movsd (%r11, %rax, 1), %xmm4
    movsd (%r13, %rax, 1), %xmm5
    
    pxor %xmm6, %xmm6
    xorq %r15, %r15
    
.step2_sum:
    cmpq %r15, %rdi
    jge .step2_sum_done
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %r14, %rax
    salq $3, %rax
    movsd (%rsi, %rax, 1), %xmm7
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r12, %rax, 1), %xmm8
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    incq %r15
    jmp .step2_sum
    
.step2_sum_done:
    movsd 8(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    movq %r14, %rax
    salq $3, %rax
    movsd %xmm4, (%r11, %rax, 1)
    
    incq %r14
    jmp .step2
    
.step2_done:
    # Step 3: w = w + alpha * A * x
    xorq %r14, %r14
    
.step3:
    cmpq %r14, %rdi
    jge .step3_done
    
    movq %r14, %rax
    salq $3, %rax
    
    movsd (%r10, %rax, 1), %xmm4
    
    pxor %xmm5, %xmm5
    xorq %r15, %r15
    
.step3_sum:
    cmpq %r15, %rdi
    jge .step3_sum_done
    
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    salq $3, %rax
    movsd (%rsi, %rax, 1), %xmm6
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r11, %rax, 1), %xmm7
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    incq %r15
    jmp .step3_sum
    
.step3_sum_done:
    movsd (%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    movq %r14, %rax
    salq $3, %rax
    movsd %xmm4, (%r10, %rax, 1)
    
    incq %r14
    jmp .step3
    
.step3_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
