.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Save parameters on stack
    mov %r8, -16(%rbp)      # nm
    mov %r9, -24(%rbp)      # E
    
    # Get pointer arguments from stack
    mov 16(%rbp), %r10      # A
    mov 24(%rbp), %r11      # B
    mov 32(%rbp), %r12      # F
    mov 40(%rbp), %r13      # C
    mov 48(%rbp), %r14      # D
    mov 56(%rbp), %r15      # G
    
    # Restore E from saved location
    mov -24(%rbp), %r9
    
    # First: compute E = A * B (ni x nk times nk x nj = ni x nj)
    xor %rax, %rax          # i = 0
.L_E_i:
    cmp %rax, %rdi
    jge .L_E_done
    
    xor %rbx, %rbx          # j = 0
.L_E_j:
    cmp %rbx, %rsi
    jge .L_E_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rcx, %rcx          # k = 0
    
.L_E_k:
    cmp %rcx, %rdx
    jge .L_E_k_done
    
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
    jmp .L_E_k
    
.L_E_k_done:
    mov %rax, %r8
    imul %rsi, %r8
    add %rbx, %r8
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
    cmp %rax, %rsi
    jge .L_F_done
    
    xor %rbx, %rbx          # j = 0
.L_F_j:
    cmp %rbx, %rdx           # rdx = nl
    jge .L_F_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rcx, %rcx          # k = 0
    mov -16(%rbp), %r8      # nm
    
.L_F_k:
    cmp %rcx, %r8
    jge .L_F_k_done
    
    mov %rax, %r10
    imul -16(%rbp), %r10    # nm
    add %rcx, %r10
    movsd (%r13, %r10, 8), %xmm1
    
    mov %rcx, %r10
    imul %rdx, %r10          # nl
    add %rbx, %r10
    movsd (%r14, %r10, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_F_k
    
.L_F_k_done:
    mov %rax, %r10
    imul %rdx, %r10          # nl
    add %rbx, %r10
    movsd %xmm0, (%r12, %r10, 8)
    
    inc %rbx
    jmp .L_F_j
    
.L_F_j_done:
    inc %rax
    jmp .L_F_i
    
.L_F_done:
    # Third: compute G = E * F (ni x nj times nj x nl = ni x nl)
    xor %rax, %rax          # i = 0
.L_G_i:
    cmp %rax, %rdi
    jge .L_G_done
    
    xor %rbx, %rbx          # j = 0
.L_G_j:
    cmp %rbx, %rdx          # nl
    jge .L_G_j_done
    
    xorpd %xmm0, %xmm0      # sum = 0
    xor %rcx, %rcx          # k = 0
    
.L_G_k:
    cmp %rcx, %rsi          # nj
    jge .L_G_k_done
    
    mov %rax, %r8
    imul %rsi, %r8
    add %rcx, %r8
    movsd (%r9, %r8, 8), %xmm1
    
    mov %rcx, %r8
    imul %rdx, %r8          # nl
    add %rbx, %r8
    movsd (%r12, %r8, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L_G_k
    
.L_G_k_done:
    mov %rax, %r8
    imul %rdx, %r8          # nl
    add %rbx, %r8
    movsd %xmm0, (%r15, %r8, 8)
    
    inc %rbx
    jmp .L_G_j
    
.L_G_j_done:
    inc %rax
    jmp .L_G_i
    
.L_G_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
