.globl gemver
.p2align 4
gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack: [return_addr, w, x, y, z]
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    
    # Stack offsets after push/sub:
    # rsp+0-47: local variables
    # rsp+48: return address
    # rsp+56: w
    # rsp+64: x
    # rsp+72: y
    # rsp+80: z
    
    mov %rdi, %r12           # r12 = n
    movsd %xmm0, 0(%rsp)     # save alpha
    movsd %xmm1, 8(%rsp)     # save beta
    mov %rsi, %r13           # r13 = A
    mov %rdx, %r14           # r14 = u1
    mov %rcx, %r15           # r15 = v1
    mov %r8, 16(%rsp)        # save u2
    mov %r9, 24(%rsp)        # save v2
    
    # Get w, x, y, z from stack
    mov 56(%rsp), %rbx       # rbx = w
    mov 64(%rsp), %r8        # r8 = x
    mov 72(%rsp), %r9        # r9 = y
    mov 80(%rsp), %r10       # r10 = z
    
    # Phase 1: Update A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %rax, %rax           # rax = i = 0
.L_update_A_i:
    cmp %r12, %rax
    jge .L_update_A_done
    
    xor %rcx, %rcx           # rcx = j = 0
.L_update_A_j:
    cmp %r12, %rcx
    jge .L_update_A_i_next
    
    # Load A[i][j]
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx, 8), %xmm2
    
    # Load u1[i], v1[j], u2[i], v2[j]
    movsd (%r14, %rax, 8), %xmm3   # xmm3 = u1[i]
    movsd (%r15, %rcx, 8), %xmm4   # xmm4 = v1[j]
    mov 16(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm5   # xmm5 = u2[i]
    mov 24(%rsp), %rsi
    movsd (%rsi, %rcx, 8), %xmm6   # xmm6 = v2[j]
    
    # A[i][j] += u1[i] * v1[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # A[i][j] += u2[i] * v2[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm2
    
    # Store A[i][j]
    movsd %xmm2, (%r13, %rdx, 8)
    
    inc %rcx
    jmp .L_update_A_j
    
.L_update_A_i_next:
    inc %rax
    jmp .L_update_A_i
    
.L_update_A_done:
    # Phase 2: x[i] <- x[i] + beta * sum_j A[j][i] * y[j]
    xor %rax, %rax           # rax = i = 0
.L_phase2_i:
    cmp %r12, %rax
    jge .L_phase2_done
    
    pxor %xmm2, %xmm2       # xmm2 = sum = 0.0
    xor %rcx, %rcx           # rcx = j = 0
    
.L_phase2_j:
    cmp %r12, %rcx
    jge .L_phase2_j_done
    
    # Load A[j][i]
    mov %rcx, %rdx
    imul %r12, %rdx
    add %rax, %rdx
    movsd (%r13, %rdx, 8), %xmm3
    
    # Load y[j]
    movsd (%r9, %rcx, 8), %xmm4
    
    # sum += A[j][i] * y[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .L_phase2_j
    
.L_phase2_j_done:
    # x[i] += beta * sum
    movsd 8(%rsp), %xmm3    # xmm3 = beta
    mulsd %xmm3, %xmm2
    movsd (%r8, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8, %rax, 8)
    
    inc %rax
    jmp .L_phase2_i
    
.L_phase2_done:
    # Phase 3: x[i] <- x[i] + z[i]
    xor %rax, %rax           # rax = i = 0
.L_phase3_i:
    cmp %r12, %rax
    jge .L_phase3_done
    
    movsd (%r8, %rax, 8), %xmm2
    movsd (%r10, %rax, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %rax
    jmp .L_phase3_i
    
.L_phase3_done:
    # Phase 4: w[i] <- w[i] + alpha * sum_j A[i][j] * x[j]
    xor %rax, %rax           # rax = i = 0
.L_phase4_i:
    cmp %r12, %rax
    jge .L_phase4_done
    
    pxor %xmm2, %xmm2       # xmm2 = sum = 0.0
    xor %rcx, %rcx           # rcx = j = 0
    
.L_phase4_j:
    cmp %r12, %rcx
    jge .L_phase4_j_done
    
    # Load A[i][j]
    mov %rax, %rdx
    imul %r12, %rdx
    add %rcx, %rdx
    movsd (%r13, %rdx, 8), %xmm3
    
    # Load x[j]
    movsd (%r8, %rcx, 8), %xmm4
    
    # sum += A[i][j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .L_phase4_j
    
.L_phase4_j_done:
    # w[i] += alpha * sum
    movsd 0(%rsp), %xmm3    # xmm3 = alpha
    mulsd %xmm3, %xmm2
    movsd (%rbx, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %rax, 8)
    
    inc %rax
    jmp .L_phase4_i
    
.L_phase4_done:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
