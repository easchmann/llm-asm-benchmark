.section .text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
# 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    
    # Save parameters
    mov %rdi, %r12      # ni
    mov %rsi, %r13     # nj
    mov %rdx, %r14     # nk
    mov %rcx, %r15     # nl
    mov %r8, %rbx      # nm
    mov %r9, %r10      # E
    
    # Load from stack and save locally
    mov 16(%rbp), %rax  # A
    mov %rax, -8(%rbp)
    mov 24(%rbp), %rax  # B
    mov %rax, -16(%rbp)
    mov 32(%rbp), %rax  # F
    mov %rax, -24(%rbp)
    mov 40(%rbp), %rax  # C
    mov %rax, -32(%rbp)
    mov 48(%rbp), %rax  # D
    mov %rax, -40(%rbp)
    mov 56(%rbp), %rax  # G
    mov %rax, -48(%rbp)
    
    # Compute E = A * B
    xor %r8, %r8        # i = 0
.loop_E_i:
    cmp %r12, %r8
    jge .end_E
    
    xor %r9, %r9        # j = 0
.loop_E_j:
    cmp %r13, %r9
    jge .next_E_i
    
    # E[i*nj + j] = sum of A[i*nk + k] * B[k*nj + j]
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xor %rcx, %rcx      # k = 0
    
.loop_E_k:
    cmp %r14, %rcx
    jge .store_E
    
    # Load A[i*nk + k]
    mov -8(%rbp), %rax  # A
    mov %r8, %rdx
    imul %r14, %rdx
    add %rcx, %rdx
    vmovsd (%rax,%rdx,8), %xmm1
    
    # Load B[k*nj + j]
    mov -16(%rbp), %rax # B
    mov %rcx, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    vmovsd (%rax,%rdx,8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rcx
    jmp .loop_E_k
    
.store_E:
    mov %r10, %rax      # E
    mov %r8, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    vmovsd %xmm0, (%rax,%rdx,8)
    
    inc %r9
    jmp .loop_E_j
    
.next_E_i:
    inc %r8
    jmp .loop_E_i
    
.end_E:
    # Compute F = C * D
    xor %r8, %r8        # i = 0
.loop_F_i:
    cmp %r13, %r8
    jge .end_F
    
    xor %r9, %r9        # j = 0
.loop_F_j:
    cmp %r15, %r9
    jge .next_F_i
    
    # F[i*nl + j] = sum of C[i*nm + k] * D[k*nl + j]
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xor %rcx, %rcx      # k = 0
    
.loop_F_k:
    cmp %rbx, %rcx
    jge .store_F
    
    # Load C[i*nm + k]
    mov -32(%rbp), %rax # C
    mov %r8, %rdx
    imul %rbx, %rdx
    add %rcx, %rdx
    vmovsd (%rax,%rdx,8), %xmm1
    
    # Load D[k*nl + j]
    mov -40(%rbp), %rax # D
    mov %rcx, %rdx
    imul %r15, %rdx
    add %r9, %rdx
    vmovsd (%rax,%rdx,8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rcx
    jmp .loop_F_k
    
.store_F:
    mov -24(%rbp), %rax # F
    mov %r8, %rdx
    imul %r15, %rdx
    add %r9, %rdx
    vmovsd %xmm0, (%rax,%rdx,8)
    
    inc %r9
    jmp .loop_F_j
    
.next_F_i:
    inc %r8
    jmp .loop_F_i
    
.end_F:
    # Compute G = E * F
    xor %r8, %r8        # i = 0
.loop_G_i:
    cmp %r12, %r8
    jge .end_G
    
    xor %r9, %r9        # j = 0
.loop_G_j:
    cmp %r15, %r9
    jge .next_G_i
    
    # G[i*nl + j] = sum of E[i*nj + k] * F[k*nl + j]
    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xor %rcx, %rcx      # k = 0
    
.loop_G_k:
    cmp %r13, %rcx
    jge .store_G
    
    # Load E[i*nj + k]
    mov %r10, %rax      # E
    mov %r8, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    vmovsd (%rax,%rdx,8), %xmm1
    
    # Load F[k*nl + j]
    mov -24(%rbp), %rax # F
    mov %rcx, %rdx
    imul %r15, %rdx
    add %r9, %rdx
    vmovsd (%rax,%rdx,8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    inc %rcx
    jmp .loop_G_k
    
.store_G:
    mov -48(%rbp), %rax # G
    mov %r8, %rdx
    imul %r15, %rdx
    add %r9, %rdx
    vmovsd %xmm0, (%rax,%rdx,8)
    
    inc %r9
    jmp .loop_G_j
    
.next_G_i:
    inc %r8
    jmp .loop_G_i
    
.end_G:
    # Restore and return
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
