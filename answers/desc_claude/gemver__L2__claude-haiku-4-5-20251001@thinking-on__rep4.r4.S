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
    subq $32, %rsp
    
    # Store alpha and beta on stack
    movsd %xmm0, -24(%rbp)
    movsd %xmm1, -32(%rbp)
    
    # Get stack arguments (offsets from rbp after pushq %rbp)
    movq 16(%rbp), %r10    # v2
    movq 24(%rbp), %r11    # w
    movq 32(%rbp), %r12    # x
    movq 40(%rbp), %r13    # y
    movq 48(%rbp), %r14    # z
    
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xorq %r15, %r15
    
.step1_i_loop:
    cmpq %rdi, %r15
    jge .step1_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%rcx, %rax), %xmm2     # u1[i]
    movsd (%r9, %rax), %xmm3      # u2[i]
    
    xorq %rbx, %rbx
    
.step1_j_loop:
    cmpq %rdi, %rbx
    jge .step1_i_next
    
    movq %rbx, %rax
    salq $3, %rax
    movsd (%r8, %rax), %xmm4      # v1[j]
    movsd (%r10, %rax), %xmm5     # v2[j]
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %rbx, %rax
    salq $3, %rax
    movsd (%rdx, %rax), %xmm6
    
    movapd %xmm2, %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    movsd %xmm6, (%rdx, %rax)
    
    incq %rbx
    jmp .step1_j_loop
    
.step1_i_next:
    incq %r15
    jmp .step1_i_loop
    
.step1_done:
    # Step 2: x = x + beta * A^T * y + z
    xorq %r15, %r15
    
.step2_i_loop:
    cmpq %rdi, %r15
    jge .step2_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r12, %rax), %xmm4     # x[i]
    movsd (%r14, %rax), %xmm5     # z[i]
    
    xorpd %xmm6, %xmm6
    xorq %rbx, %rbx
    
.step2_j_loop:
    cmpq %rdi, %rbx
    jge .step2_sum_done
    
    movq %rbx, %rax
    imulq %rdi, %rax
    addq %r15, %rax
    salq $3, %rax
    movsd (%rdx, %rax), %xmm7     # A[j][i]
    
    movq %rbx, %r8_tmp
    salq $3, %r8_tmp
    movsd (%r13, %r8_tmp), %xmm8  # y[j]
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    incq %rbx
    jmp .step2_j_loop
    
.step2_sum_done:
    movsd -32(%rbp), %xmm7        # beta
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    movq %r15, %rax
    salq $3, %rax
    movsd %xmm4, (%r12, %rax)
    
    incq %r15
    jmp .step2_i_loop
    
.step2_done:
    # Step 3: w = w + alpha * A * x
    xorq %r15, %r15
    
.step3_i_loop:
    cmpq %rdi, %r15
    jge .step3_done
    
    movq %r15, %rax
    salq $3, %rax
    movsd (%r11, %rax), %xmm4     # w[i]
    
    xorpd %xmm5, %xmm5
    xorq %rbx, %rbx
    
.step3_j_loop:
    cmpq %rdi, %rbx
    jge .step3_sum_done
    
    movq %r15, %rax
    imulq %rdi, %rax
    addq %rbx, %rax
    salq $3, %rax
    movsd (%rdx, %rax), %xmm6     # A[i][j]
    
    movq %rbx, %r8_tmp
    salq $3, %r8_tmp
    movsd (%r12, %r8_tmp), %xmm7  # x[j]
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    incq %rbx
    jmp .step3_j_loop
    
.step3_sum_done:
    movsd -24(%rbp), %xmm6        # alpha
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    movq %r15, %rax
    salq $3, %rax
    movsd %xmm4, (%r11, %rax)
    
    incq %r15
    jmp .step3_i_loop
    
.step3_done:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
