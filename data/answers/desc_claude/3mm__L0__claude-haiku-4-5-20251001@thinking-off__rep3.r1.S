.globl mm3

mm3:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov 16(%rbp), %r10
    mov 24(%rbp), %r11
    mov 32(%rbp), %r12
    mov 40(%rbp), %r13
    mov 48(%rbp), %r14
    mov 56(%rbp), %r15
    
    mov %r8, -8(%rbp)   # Save nm
    mov %rcx, -16(%rbp) # Save nl
    
    # E = A * B
    xor %rax, %rax
.Le_i:
    cmp %rdi, %rax
    jge .Le_done
    xor %rbx, %rbx
.Le_j:
    cmp %rsi, %rbx
    jge .Le_j_done
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.Le_k:
    cmp %rdx, %rcx
    jge .Le_k_done
    
    mov %rax, %r8
    imul %rdx, %r8
    add %rcx, %r8
    movsd (%r10, %r8, 8), %xmm1
    
    mov %rcx, %r8
    imul %rsi, %r8
    add %rbx, %r8
    movsd (%r11, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Le_k
    
.Le_k_done:
    mov %rax, %r8
    imul %rsi, %r8
    add %rbx, %r8
    movsd %xmm0, (%r9, %r8, 8)
    
    inc %rbx
    jmp .Le_j
.Le_j_done:
    inc %rax
    jmp .Le_i
.Le_done:
    
    # F = C * D
    xor %rax, %rax
.Lf_i:
    cmp %rsi, %rax
    jge .Lf_done
    xor %rbx, %rbx
.Lf_j:
    cmp -16(%rbp), %rbx
    jge .Lf_j_done
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.Lf_k:
    cmp -8(%rbp), %rcx
    jge .Lf_k_done
    
    mov %rax, %r8
    imul -8(%rbp), %r8
    add %rcx, %r8
    movsd (%r13, %r8, 8), %xmm1
    
    mov %rcx, %r8
    imul -16(%rbp), %r8
    add %rbx, %r8
    movsd (%r14, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Lf_k
    
.Lf_k_done:
    mov %rax, %r8
    imul -16(%rbp), %r8
    add %rbx, %r8
    movsd %xmm0, (%r12, %r8, 8)
    
    inc %rbx
    jmp .Lf_j
.Lf_j_done:
    inc %rax
    jmp .Lf_i
.Lf_done:
    
    # G = E * F
    xor %rax, %rax
.Lg_i:
    cmp %rdi, %rax
    jge .Lg_done
    xor %rbx, %rbx
.Lg_j:
    cmp -16(%rbp), %rbx
    jge .Lg_j_done
    
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.Lg_k:
    cmp %rsi, %rcx
    jge .Lg_k_done
    
    mov %rax, %r8
    imul %rsi, %r8
    add %rcx, %r8
    movsd (%r9, %r8, 8), %xmm1
    
    mov %rcx, %r8
    imul -16(%rbp), %r8
    add %rbx, %r8
    movsd (%r12, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Lg_k
    
.Lg_k_done:
    mov %rax, %r8
    imul -16(%rbp), %r8
    add %rbx, %r8
    movsd %xmm0, (%r15, %r8, 8)
    
    inc %rbx
    jmp .Lg_j
.Lg_j_done:
    inc %rax
    jmp .Lg_i
.Lg_done:
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
