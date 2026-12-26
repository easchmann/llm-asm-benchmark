.globl gemver

gemver:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z
    
    mov r14, rdi                    # r14 = n
    movsd %xmm0, -8(%rbp)           # store alpha
    movsd %xmm1, -16(%rbp)          # store beta
    
    mov r10, qword ptr [rbp+16]     # r10 = w
    mov r11, qword ptr [rbp+24]     # r11 = x
    mov r12, qword ptr [rbp+32]     # r12 = y
    mov r13, qword ptr [rbp+40]     # r13 = z
    
    # Phase 1: Update A matrix
    xor r8d, r8d                    # i = 0
    
.phase1_i:
    cmp r8, r14
    jge .phase1_end
    
    mov rax, r8
    imul rax, 8
    movsd (rdx, rax), %xmm2         # xmm2 = u1[i]
    mov r9, qword ptr [rbp-40]      # load u2 base from original r8
    
    xor r9d, r9d
    
.phase1_j:
    cmp r9, r14
    jge .phase1_i_next
    
    mov rax, r8
    imul rax, r14
    add rax, r9
    imul rax, 8
    
    mov rbx, r9
    imul rbx, 8
    movsd (rcx, rbx), %xmm3         # xmm3 = v1[j]
    
    movsd (rsi, rax), %xmm4         # xmm4 = A[i*n+j]
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    
    movsd (rsi, rax), %xmm4
    
    inc r9
    jmp .phase1_j
    
.phase1_i_next:
    inc r8
    jmp .phase1_i
    
.phase1_end:
    
    # Phase 2: Update x
    xor r8d, r8d                    # i = 0
    
.phase2_i:
    cmp r8, r14
    jge .phase2_end
    
    mov rax, r8
    imul rax, 8
    movsd (r11, rax), %xmm6         # xmm6 = x[i]
    
    xor r9d, r9d                    # j = 0
    
.phase2_j:
    cmp r9, r14
    jge .phase2_i_next
    
    mov rax, r9
    imul rax, r14
    add rax, r8
    imul rax, 8
    movsd (rsi, rax), %xmm2         # xmm2 = A[j*n+i]
    
    mov rbx, r9
    imul rbx, 8
    movsd (r12, rbx), %xmm3         # xmm3 = y[j]
    
    movsd -16(%rbp), %xmm4          # xmm4 = beta
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    
    inc r9
    jmp .phase2_j
    
.phase2_i_next:
    mov rax, r8
    imul rax, 8
    movsd %xmm6, (r11, rax)
    
    inc r8
    jmp .phase2_i
    
.phase2_end:
    
    # Phase 3: x[i] += z[i]
    xor r8d, r8d
    
.phase3_loop:
    cmp r8, r14
    jge .phase3_end
    
    mov rax, r8
    imul rax, 8
    movsd (r11, rax), %xmm2
    movsd (r13, rax), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (r11, rax)
    
    inc r8
    jmp .phase3_loop
    
.phase3_end:
    
    # Phase 4: Update w
    xor r8d, r8d                    # i = 0
    
.phase4_i:
    cmp r8, r14
    jge .phase4_end
    
    mov rax, r8
    imul rax, 8
    movsd (r10, rax), %xmm6         # xmm6 = w[i]
    
    xor r9d, r9d                    # j = 0
    
.phase4_j:
    cmp r9, r14
    jge .phase4_i_next
    
    mov rax, r8
    imul rax, r14
    add rax, r9
    imul rax, 8
    movsd (rsi, rax), %xmm2         # xmm2 = A[i*n+j]
    
    mov rbx, r9
    imul rbx, 8
    movsd (r11, rbx), %xmm3         # xmm3 = x[j]
    
    movsd -8(%rbp), %xmm4           # xmm4 = alpha
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    
    inc r9
    jmp .phase4_j
    
.phase4_i_next:
    mov rax, r8
    imul rax, 8
    movsd %xmm6, (r10, rax)
    
    inc r8
    jmp .phase4_i
    
.phase4_end:
    
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
