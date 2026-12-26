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
    
    # Store alpha and beta on stack
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    
    # Load stack arguments
    movq 16(%rbp), %r10    # v2
    movq 24(%rbp), %r11    # w
    movq 32(%rbp), %r12    # x
    movq 40(%rbp), %r13    # y
    movq 48(%rbp), %r14    # z
    
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xorq %r15, %r15        # i = 0
    
.step1_i:
    cmpq %rdi, %r15
    jge .step1_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%rcx, %rax, 1), %xmm2   # u1[i]
    movsd (%r9, %rax, 1), %xmm3    # u2[i]
    
    xorq %rbx, %rbx        # j = 0
    
.step1_j:
    cmpq %rdi, %rbx
    jge .step1_i_next
    
    movq %rbx, %rax
    salq $3, %rax
    movsd (%r8, %rax, 1), %xmm4    # v1[j]
    movsd (%r10, %rax, 1), %xmm5   # v2[j]
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %rbx, %rax
    salq $3, %rax
    movsd (%rdx, %rax, 1), %xmm6
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, (%rdx, %rax, 1)
    
    incq %rbx
    jmp .step1_j
    
.step1_i_next:
    incq %r15
    jmp .step1_i
    
.step1_done:
    # Step 2: x = x + beta * A^T * y + z
    xorq %r15, %r15
    
.step2:
    cmpq %rdi, %r15
    jge .step2_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r12, %rax, 1), %xmm4
    movsd (%r14, %rax, 1), %xmm5
    
    pxor %xmm6, %xmm6
    xorq %rbx, %rbx
    
.step2_sum:
    cmpq %rdi, %rbx
    jge .step2_sum_done
    
    movq %rbx, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    salq $3, %rax
    movsd (%rdx, %rax, 1), %xmm7
    
    movq %rbx, %rax
    salq $3, %rax
    movsd (%r13, %rax, 1), %xmm8
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    incq %rbx
    jmp .step2_sum
    
.step2_sum_done:
    movsd 8(%rsp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    movq %r15, %rax
    salq $3, %rax
    movsd %xmm4, (%r12, %rax, 1)
    
    incq %r15
    jmp .step2
    
.step2_done:
    # Step 3: w = w + alpha * A * x
    xorq %r15, %r15
    
.step3:
    cmpq %rdi, %r15
    jge .step3_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r11, %rax, 1), %xmm4
    
    pxor %xmm5, %xmm5
    xorq %rbx, %rbx
    
.step3_sum:
    cmpq %rdi, %rbx
    jge .step3_sum_done
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %rbx, %rax
    salq $3, %rax
    movsd (%rdx, %rax, 1), %xmm6
    
    movq %rbx, %rax
    salq $3, %rax
    movsd (%r12, %rax, 1), %xmm7
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    incq %rbx
    jmp .step3_sum
    
.step3_sum_done:
    movsd (%rsp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    movq %r15, %rax
    salq $3, %rax
    movsd %xmm4, (%r11, %rax, 1)
    
    incq %r15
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
