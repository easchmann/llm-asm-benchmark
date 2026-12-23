.globl gemver
.section .text

gemver:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save n (use r10) and parameters
    mov r10, rdi        # n
    mov r11, [rbp+16]   # u2
    mov r12, [rbp+24]   # v2
    mov r13, [rbp+32]   # w
    mov r14, [rbp+40]   # x
    mov r15, [rbp+48]   # y
    
    # Save alpha and beta as doubles
    movq xmm15, rsi     # alpha
    movq xmm14, rdx     # beta
    
    # ===== STEP 1: A = A + u1*v1^T + u2*v2^T =====
    xor rbx, rbx        # i = 0
.L1_i:
    cmp rbx, r10
    jge .L1_end
    
    movq xmm0, [r8 + rbx*8]   # u1[i]
    movq xmm1, [r11 + rbx*8]  # u2[i]
    
    xor rdi, rdi        # j = 0
.L1_j:
    cmp rdi, r10
    jge .L1_i_next
    
    movq xmm2, [r9 + rdi*8]   # v1[j]
    movq xmm3, [r12 + rdi*8]  # v2[j]
    
    movq xmm4, xmm0
    mulsd xmm4, xmm2           # u1[i]*v1[j]
    movq xmm5, xmm1
    mulsd xmm5, xmm3           # u2[i]*v2[j]
    addsd xmm4, xmm5
    
    mov rax, rbx
    imul rax, r10
    add rax, rdi
    
    addsd xmm4, [rcx + rax*8]
    movq [rcx + rax*8], xmm4
    
    inc rdi
    jmp .L1_j
.L1_i_next:
    inc rbx
    jmp .L1_i
.L1_end:
    
    # ===== STEP 2: x = x + beta*A^T*y + z =====
    xor rbx, rbx        # i = 0
.L2_i:
    cmp rbx, r10
    jge .L2_end
    
    xorpd xmm0, xmm0    # sum = 0
    xor rdi, rdi        # j = 0
.L2_j:
    cmp rdi, r10
    jge .L2_j_end
    
    # A[j*n + i] is element (j,i) which is A^T[i,j]
    mov rax, rdi
    imul rax, r10
    add rax, rbx
    
    movq xmm1, [rcx + rax*8]
    movq xmm2, [r15 + rdi*8]   # y[j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdi
    jmp .L2_j
.L2_j_end:
    mulsd xmm0, xmm14          # beta * sum
    
    mov rax, [rbp+56]          # z pointer
    movq xmm1, [rax + rbx*8]   # z[i]
    addsd xmm0, xmm1
    
    movq xmm2, [r14 + rbx*8]   # x[i]
    addsd xmm2, xmm0
    movq [r14 + rbx*8], xmm2
    
    inc rbx
    jmp .L2_i
.L2_end:
    
    # ===== STEP 3: w = w + alpha*A*x =====
    xor rbx, rbx        # i = 0
.L3_i:
    cmp rbx, r10
    jge .L3_end
    
    xorpd xmm0, xmm0    # sum = 0
    xor rdi, rdi        # j = 0
.L3_j:
    cmp rdi, r10
    jge .L3_j_end
    
    mov rax, rbx
    imul rax, r10
    add rax, rdi
    
    movq xmm1, [rcx + rax*8]   # A[i*n + j]
    movq xmm2, [r14 + rdi*8]   # x[j]
    
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc rdi
    jmp .L3_j
.L3_j_end:
    mulsd xmm0, xmm15         # alpha * sum
    
    movq xmm1, [r13 + rbx*8]  # w[i]
    addsd xmm1, xmm0
    movq [r13 + rbx*8], xmm1
    
    inc rbx
    jmp .L3_i
.L3_end:
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
