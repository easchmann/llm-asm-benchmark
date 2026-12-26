.globl mm3

.text

mm3:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C
    # 40(%rsp) = D, 48(%rsp) = G
    
    push %rbp
    mov  %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments to local variables on stack (after push, rbp points to saved rbp)
    # Stack layout after pushes:
    # rbp+0: saved rbp
    # rbp+8: return address
    # rbp+16: A, rbp+24: B, rbp+32: F, rbp+40: C, rbp+48: D, rbp+56: G
    
    movq %rdi, -8(%rbp)          # store ni
    movq %rsi, -16(%rbp)         # store nj
    movq %rdx, -24(%rbp)         # store nk
    movq %rcx, -32(%rbp)         # store nl
    movq %r8,  -40(%rbp)         # store nm
    movq %r9,  -48(%rbp)         # store E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)         # store A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)         # store B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)         # store F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)         # store C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)         # store D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)         # store G

    # ===== Compute E = A*B  (ni x nj) =====
    movq -8(%rbp), %r10          # i loop
    xorl %edi, %edi              # i = 0
.L_E_i_loop:
    cmpq %r10, %rdi
    jge .L_E_done
    xorl %esi, %esi              # j = 0
.L_E_j_loop:
    cmpq -16(%rbp), %rsi
    jge .L_E_j_done
    # E[i*nj + j] = 0
    movq -48(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movq $0, %rdx
    movq %rdx, (%rax,%rcx,8)    # store 0 as 64-bit integer, same as 0.0
    
    # dot product over k
    xorl %edx, %edx              # k = 0
    xorpd %xmm0, %xmm0           # sum = 0
.L_E_k_loop:
    cmpq -24(%rbp), %rdx
    jge .L_E_k_done
    # load A[i*nk + k]
    movq -56(%rbp), %rax
    movq -24(%rbp), %rcx        # nk
    imulq %rdi, %rcx
    addq %rdx, %rcx
    movsd (%rax,%rcx,8), %xmm1
    # load B[k*nj + j]
    movq -64(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq %rdx, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_E_k_loop
.L_E_k_done:
    movq -48(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movsd %xmm0, (%rax,%rcx,8)
    incq %rsi
    jmp .L_E_j_loop
.L_E_j_done:
    incq %rdi
    jmp .L_E_i_loop
.L_E_done:

    # ===== Compute F = C*D  (nj x nl) =====
    movq -16(%rbp), %r10         # i loop
    xorl %edi, %edi
.L_F_i_loop:
    cmpq %r10, %rdi
    jge .L_F_done
    xorl %esi, %esi              # j loop
.L_F_j_loop:
    cmpq -32(%rbp), %rsi
    jge .L_F_j_done
    # F[i*nl + j] = 0
    movq -72(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movq $0, %rdx
    movq %rdx, (%rax,%rcx,8)
    
    xorl %edx, %edx              # k = 0
    xorpd %xmm0, %xmm0
.L_F_k_loop:
    cmpq -40(%rbp), %rdx
    jge .L_F_k_done
    # load C[i*nm + k]
    movq -80(%rbp), %rax
    movq -40(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rdx, %rcx
    movsd (%rax,%rcx,8), %xmm1
    # load D[k*nl + j]
    movq -88(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdx, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_F_k_loop
.L_F_k_done:
    movq -72(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movsd %xmm0, (%rax,%rcx,8)
    incq %rsi
    jmp .L_F_j_loop
.L_F_j_done:
    incq %rdi
    jmp .L_F_i_loop
.L_F_done:

    # ===== Compute G = E*F  (ni x nl) =====
    movq -8(%rbp), %r10          # i loop
    xorl %edi, %edi
.L_G_i_loop:
    cmpq %r10, %rdi
    jge .L_G_done
    xorl %esi, %esi              # j loop
.L_G_j_loop:
    cmpq -32(%rbp), %rsi
    jge .L_G_j_done
    # G[i*nl + j] = 0
    movq -96(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movq $0, %rdx
    movq %rdx, (%rax,%rcx,8)
    
    xorl %edx, %edx              # k = 0
    xorpd %xmm0, %xmm0
.L_G_k_loop:
    cmpq -16(%rbp), %rdx         # nj
    jge .L_G_k_done
    # load E[i*nj + k]
    movq -48(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rdx, %rcx
    movsd (%rax,%rcx,8), %xmm1
    # load F[k*nl + j]
    movq -72(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdx, %rcx
    addq %rsi, %rcx
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_G_k_loop
.L_G_k_done:
    movq -96(%rbp), %rax
    movq -32(%rbp), %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    movsd %xmm0, (%rax,%rcx,8)
    incq %rsi
    jmp .L_G_j_loop
.L_G_j_done:
    incq %rdi
    jmp .L_G_i_loop
.L_G_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
