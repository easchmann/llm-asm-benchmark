.section .text
.globl gemver

gemver:
    push rbp
    mov rbp, rsp
    push rbx
    push r14
    push r15
    sub rsp, 16
    
    # Load stack arguments
    mov r10, 16(%rbp)   # w
    mov r11, 24(%rbp)   # x
    mov r12, 32(%rbp)   # y
    mov r13, 40(%rbp)   # z
    
    # Store alpha and beta on stack
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xor r14, r14        # i = 0
    
.step1_i:
    cmp r14, rdi
    jge .step1_done
    
    mov rax, r14
    shl rax, 3
    movsd (rdx, rax), %xmm2  # u1[i]
    movsd (r8, rax), %xmm3   # u2[i]
    
    xor r15, r15        # j = 0
    
.step1_j:
    cmp r15, rdi
    jge .step1_i_next
    
    mov rax, r14
    imul rax, rdi
    add rax, r15
    shl rax, 3
    
    movsd (rsi, rax), %xmm4
    
    mov rbx, r15
    shl rbx, 3
    movsd (rcx, rbx), %xmm5
    movsd (r9, rbx), %xmm6
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm4
    
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4
    
    mov rax, r14
    imul rax, rdi
    add rax, r15
    shl rax, 3
    movsd %xmm4, (rsi, rax)
    
    inc r15
    jmp .step1_j
    
.step1_i_next:
    inc r14
    jmp .step1_i
    
.step1_done:
    # Step 2: x = x + beta * A^T * y + z
    xor r14, r14
    
.step2:
    cmp r14, rdi
    jge .step2_done
    
    mov rax, r14
    shl rax, 3
    
    movsd (r11, rax), %xmm4
    movsd (r13, rax), %xmm5
    
    pxor %xmm6, %xmm6
    xor r15, r15
    
.step2_sum:
    cmp r15, rdi
    jge .step2_sum_done
    
    mov rax, r15
    imul rax, rdi
    add rax, r14
    shl rax, 3
    movsd (rsi, rax), %xmm7
    
    mov rax, r15
    shl rax, 3
    movsd (r12, rax), %xmm8
    
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    inc r15
    jmp .step2_sum
    
.step2_sum_done:
    movsd -16(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    addsd %xmm6, %xmm4
    
    mov rax, r14
    shl rax, 3
    movsd %xmm4, (r11, rax)
    
    inc r14
    jmp .step2
    
.step2_done:
    # Step 3: w = w + alpha * A * x
    xor r14, r14
    
.step3:
    cmp r14, rdi
    jge .step3_done
    
    mov rax, r14
    shl rax, 3
    
    movsd (r10, rax), %xmm4
    
    pxor %xmm5, %xmm5
    xor r15, r15
    
.step3_sum:
    cmp r15, rdi
    jge .step3_sum_done
    
    mov rax, r14
    imul rax, rdi
    add rax, r15
    shl rax, 3
    movsd (rsi, rax), %xmm6
    
    mov rax, r15
    shl rax, 3
    movsd (r11, rax), %xmm7
    
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    inc r15
    jmp .step3_sum
    
.step3_sum_done:
    movsd -8(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    mov rax, r14
    shl rax, 3
    movsd %xmm4, (r10, rax)
    
    inc r14
    jmp .step3
    
.step3_done:
    add rsp, 16
    pop r15
    pop r14
    pop rbx
    pop rbp
    ret
