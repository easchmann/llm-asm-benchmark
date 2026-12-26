.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # Save all arguments on stack
    # rbp is at 0(%rsp) after pushes, so:
    # -8(%rbp) = rbx, -16(%rbp) = r12, -24(%rbp) = r13
    # -32(%rbp) = r14, -40(%rbp) = r15, then 64 bytes more
    
    mov %rdi, -48(%rbp)     # ni
    mov %rsi, -56(%rbp)     # nj
    mov %rdx, -64(%rbp)     # nk
    mov %rcx, -72(%rbp)     # nl
    mov %r8, -80(%rbp)      # nm
    mov %r9, -88(%rbp)      # E
    
    # Get pointer arguments from stack
    mov 16(%rbp), %r12      # A
    mov 24(%rbp), %r11      # B
    mov 32(%rbp), %r13      # F
    mov 40(%rbp), %r10      # C
    mov 48(%rbp), %r14      # D
    mov 56(%rbp), %r15      # G
    
    # First: compute E = A * B (ni x nk times nk x nj = ni x nj)
    xor %rax, %rax          # i = 0
.L_E_i:
    mov -48(%rbp), %rcx     # ni
    cmp %rax, %rcx
    jle .L_E_done
    
    xor %rbx, %rbx          # j = 0
.L_E_j:
    mov -56(%rbp), %rcx     # nj
    cmp %rbx, %rcx
    jle .L_E_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rdx, %rdx          # k = 0
    
.L_E_k:
    mov -64(%rbp), %rcx     # nk
    cmp %rdx, %rcx
    jle .L_E_k_done
    
    mov %rax, %r8
    imul -64(%rbp), %r8     # nk
    add %rdx, %r8
    movsd (%r12, %r8, 8), %xmm1
    
    mov %rdx, %r8
    imul -56(%rbp), %r8     # nj
    add %rbx, %r8
    movsd (%r11, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_E_k
    
.L_E_k_done:
    mov %rax, %r8
    imul -56(%rbp), %r8     # nj
    add %rbx, %r8
    mov -88(%rbp), %r9      # load E pointer
    movsd %xmm0, (%r9, %r8, 8)
    
    inc %rbx
    jmp .L_E_j
    
.L_E_j_done:
    inc %rax
    jmp .L_E_i
    
.L_E_done:
    # Second: compute F = C * D (nj x nm times nm x nl = nj x nl)
    xor %rax, %rax          # i = 0
.L_F_i:
    mov -56(%rbp), %rcx     # nj
    cmp %rax, %rcx
    jle .L_F_done
    
    xor %rbx, %rbx          # j = 0
.L_F_j:
    mov -72(%rbp), %rcx     # nl
    cmp %rbx, %rcx
    jle .L_F_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rdx, %rdx          # k = 0
    
.L_F_k:
    mov -80(%rbp), %rcx     # nm
    cmp %rdx, %rcx
    jle .L_F_k_done
    
    mov %rax, %r8
    imul -80(%rbp), %r8     # nm
    add %rdx, %r8
    movsd (%r10, %r8, 8), %xmm1
    
    mov %rdx, %r8
    imul -72(%rbp), %r8     # nl
    add %rbx, %r8
    movsd (%r14, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_F_k
    
.L_F_k_done:
    mov %rax, %r8
    imul -72(%rbp), %r8     # nl
    add %rbx, %r8
    movsd %xmm0, (%r13, %r8, 8)
    
    inc %rbx
    jmp .L_F_j
    
.L_F_j_done:
    inc %rax
    jmp .L_F_i
    
.L_F_done:
    # Third: compute G = E * F (ni x nj times nj x nl = ni x nl)
    xor %rax, %rax          # i = 0
.L_G_i:
    mov -48(%rbp), %rcx     # ni
    cmp %rax, %rcx
    jle .L_G_done
    
    xor %rbx, %rbx          # j = 0
.L_G_j:
    mov -72(%rbp), %rcx     # nl
    cmp %rbx, %rcx
    jle .L_G_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rdx, %rdx          # k = 0
    
.L_G_k:
    mov -56(%rbp), %rcx     # nj
    cmp %rdx, %rcx
    jle .L_G_k_done
    
    mov %rax, %r8
    imul -56(%rbp), %r8     # nj
    add %rdx, %r8
    mov -88(%rbp), %r9      # load E pointer
    movsd (%r9, %r8, 8), %xmm1
    
    mov %rdx, %r8
    imul -72(%rbp), %r8     # nl
    add %rbx, %r8
    movsd (%r13, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .L_G_k
    
.L_G_k_done:
    mov %rax, %r8
    imul -72(%rbp), %r8     # nl
    add %rbx, %r8
    movsd %xmm0, (%r15, %r8, 8)
    
    inc %rbx
    jmp .L_G_j
    
.L_G_j_done:
    inc %rax
    jmp .L_G_i
    
.L_G_done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
