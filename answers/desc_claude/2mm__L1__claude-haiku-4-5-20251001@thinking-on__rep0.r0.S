.globl mm2
mm2:
    push %r15
    push %r14
    push %r13
    push %r12
    push %rbx
    
    # Load B, C, D pointers from stack
    # After 5 pushes: [rsp+48]=B, [rsp+56]=C, [rsp+64]=D
    mov 48(%rsp), %r10     # B pointer
    mov 56(%rsp), %r11     # C pointer
    mov 64(%rsp), %rbx     # D pointer
    
    # Register usage:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # r10=B, r11=C, rbx=D
    # r12=i, r13=j, r14=k, rax=temp
    
    # Part 1: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor %r12, %r12         # i = 0
.L_i_tmp:
    cmp %rdi, %r12
    jge .L_i_tmp_end
    xor %r13, %r13         # j = 0
.L_j_tmp:
    cmp %rsi, %r13
    jge .L_i_tmp_next
    xorpd %xmm2, %xmm2     # sum = 0
    xor %r14, %r14         # k = 0
.L_k_tmp:
    cmp %rdx, %r14
    jge .L_k_tmp_end
    
    # Load A[i][k]
    mov %r12, %rax
    imul %rdx, %rax        # i*nk
    add %r14, %rax         # i*nk + k
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k][j]
    mov %r14, %rax
    imul %rsi, %rax        # k*nj
    add %r13, %rax         # k*nj + j
    movsd (%r10, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r14
    jmp .L_k_tmp
.L_k_tmp_end:
    mulsd %xmm0, %xmm2     # sum *= alpha
    
    # Store tmp[i][j]
    mov %r12, %rax
    imul %rsi, %rax        # i*nj
    add %r13, %rax         # i*nj + j
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r13
    jmp .L_j_tmp
.L_i_tmp_next:
    inc %r12
    jmp .L_i_tmp
.L_i_tmp_end:
    
    # Part 2: D[i][j] = beta*D[i][j] + sum_k(tmp[i][k]*C[k][j])
    xor %r12, %r12         # i = 0
.L_i_d:
    cmp %rdi, %r12
    jge .L_i_d_end
    xor %r13, %r13         # j = 0
.L_j_d:
    cmp %rcx, %r13
    jge .L_i_d_next
    
    # Load and scale D[i][j]
    mov %r12, %rax
    imul %rcx, %rax        # i*nl
    add %r13, %rax         # i*nl + j
    movsd (%rbx, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2     # xmm2 = beta * D[i][j]
    
    xorpd %xmm3, %xmm3     # sum = 0
    xor %r14, %r14         # k = 0
.L_k_d:
    cmp %rsi, %r14
    jge .L_k_d_end
    
    # Load tmp[i][k]
    mov %r12, %rax
    imul %rsi, %rax        # i*nj
    add %r14, %rax         # i*nj + k
    movsd (%r8, %rax, 8), %xmm4
    
    # Load C[k][j]
    mov %r14, %rax
    imul %rcx, %rax        # k*nl
    add %r13, %rax         # k*nl + j
    movsd (%r11, %rax, 8), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r14
    jmp .L_k_d
.L_k_d_end:
    addsd %xmm3, %xmm2     # xmm2 = beta*D[i][j] + sum
    
    # Store D[i][j]
    mov %r12, %rax
    imul %rcx, %rax        # i*nl
    add %r13, %rax         # i*nl + j
    movsd %xmm2, (%rbx, %rax, 8)
    
    inc %r13
    jmp .L_j_d
.L_i_d_next:
    inc %r12
    jmp .L_i_d
.L_i_d_end:
    
    pop %rbx
    pop %r12
    pop %r13
    pop %r14
    pop %r15
    ret
