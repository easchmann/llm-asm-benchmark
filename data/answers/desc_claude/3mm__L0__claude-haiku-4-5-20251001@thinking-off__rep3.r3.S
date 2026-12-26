.globl mm3

mm3:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: [rsp+0]=return, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp  # Allocate space for local variables
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    # Read arguments from stack
    mov 16(%rbp), %r10   # A
    mov 24(%rbp), %r11   # B
    mov 32(%rbp), %r12   # F
    mov 40(%rbp), %r13   # C
    mov 48(%rbp), %r14   # D
    mov 56(%rbp), %r15   # G
    
    # Save parameters to stack
    mov %rdi, -48(%rbp)  # ni
    mov %rsi, -56(%rbp)  # nj
    mov %rdx, -64(%rbp)  # nk
    mov %rcx, -72(%rbp)  # nl
    mov %r8, -80(%rbp)   # nm
    
    # E = A * B
    xor %rax, %rax       # i = 0
.Le_i:
    mov -48(%rbp), %r8
    cmp %r8, %rax
    jge .Le_done
    
    xor %rbx, %rbx       # j = 0
.Le_j:
    mov -56(%rbp), %r8
    cmp %r8, %rbx
    jge .Le_j_done
    
    xorpd %xmm0, %xmm0   # sum = 0
    xor %rcx, %rcx       # k = 0
.Le_k:
    mov -64(%rbp), %r8
    cmp %r8, %rcx
    jge .Le_k_done
    
    # E[i*nj + j] += A[i*nk + k] * B[k*nj + j]
    mov %rax, %r8
    mov -64(%rbp), %rdx
    imul %rdx, %r8
    add %rcx, %r8
    movsd (%r10, %r8, 8), %xmm1  # A[i*nk + k]
    
    mov %rcx, %r8
    mov -56(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd (%r11, %r8, 8), %xmm2  # B[k*nj + j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Le_k
    
.Le_k_done:
    mov %rax, %r8
    mov -56(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd %xmm0, (%r9, %r8, 8)   # E[i*nj + j] = sum
    
    inc %rbx
    jmp .Le_j
.Le_j_done:
    inc %rax
    jmp .Le_i
.Le_done:
    
    # F = C * D
    xor %rax, %rax       # i = 0
.Lf_i:
    mov -56(%rbp), %r8
    cmp %r8, %rax
    jge .Lf_done
    
    xor %rbx, %rbx       # j = 0
.Lf_j:
    mov -72(%rbp), %r8
    cmp %r8, %rbx
    jge .Lf_j_done
    
    xorpd %xmm0, %xmm0   # sum = 0
    xor %rcx, %rcx       # k = 0
.Lf_k:
    mov -80(%rbp), %r8
    cmp %r8, %rcx
    jge .Lf_k_done
    
    # F[i*nl + j] += C[i*nm + k] * D[k*nl + j]
    mov %rax, %r8
    mov -80(%rbp), %rdx
    imul %rdx, %r8
    add %rcx, %r8
    movsd (%r13, %r8, 8), %xmm1  # C[i*nm + k]
    
    mov %rcx, %r8
    mov -72(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd (%r14, %r8, 8), %xmm2  # D[k*nl + j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Lf_k
    
.Lf_k_done:
    mov %rax, %r8
    mov -72(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd %xmm0, (%r12, %r8, 8)  # F[i*nl + j] = sum
    
    inc %rbx
    jmp .Lf_j
.Lf_j_done:
    inc %rax
    jmp .Lf_i
.Lf_done:
    
    # G = E * F
    xor %rax, %rax       # i = 0
.Lg_i:
    mov -48(%rbp), %r8
    cmp %r8, %rax
    jge .Lg_done
    
    xor %rbx, %rbx       # j = 0
.Lg_j:
    mov -72(%rbp), %r8
    cmp %r8, %rbx
    jge .Lg_j_done
    
    xorpd %xmm0, %xmm0   # sum = 0
    xor %rcx, %rcx       # k = 0
.Lg_k:
    mov -56(%rbp), %r8
    cmp %r8, %rcx
    jge .Lg_k_done
    
    # G[i*nl + j] += E[i*nj + k] * F[k*nl + j]
    mov %rax, %r8
    mov -56(%rbp), %rdx
    imul %rdx, %r8
    add %rcx, %r8
    movsd (%r9, %r8, 8), %xmm1   # E[i*nj + k]
    
    mov %rcx, %r8
    mov -72(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd (%r12, %r8, 8), %xmm2  # F[k*nl + j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Lg_k
    
.Lg_k_done:
    mov %rax, %r8
    mov -72(%rbp), %rdx
    imul %rdx, %r8
    add %rbx, %r8
    movsd %xmm0, (%r15, %r8, 8)  # G[i*nl + j] = sum
    
    inc %rbx
    jmp .Lg_j
.Lg_j_done:
    inc %rax
    jmp .Lg_i
.Lg_done:
    
    # Restore callee-saved registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    
    mov %rbp, %rsp
    pop %rbp
    ret
