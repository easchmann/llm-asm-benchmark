.globl mm3
.text

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save parameters
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # nm
    mov %r9, -48(%rbp)      # E
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     # A
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     # B
    mov 32(%rbp), %rax
    mov %rax, -72(%rbp)     # F
    mov 40(%rbp), %rax
    mov %rax, -80(%rbp)     # C
    mov 48(%rbp), %rax
    mov %rax, -88(%rbp)     # D
    mov 56(%rbp), %rax
    mov %rax, -96(%rbp)     # G
    
    # E = A * B
    xor %rax, %rax          # i
.loop_E_i:
    cmp -8(%rbp), %rax
    jge .loop_E_done
    
    xor %rcx, %rcx          # j
.loop_E_j:
    cmp -16(%rbp), %rcx
    jge .loop_E_i_next
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx          # k
.loop_E_k:
    cmp -24(%rbp), %rdx
    jge .loop_E_k_done
    
    mov %rax, %rsi
    imul -24(%rbp), %rsi
    add %rdx, %rsi
    mov -56(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm1
    
    mov %rdx, %rsi
    imul -16(%rbp), %rsi
    add %rcx, %rsi
    mov -64(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_E_k
    
.loop_E_k_done:
    mov %rax, %rsi
    imul -16(%rbp), %rsi
    add %rcx, %rsi
    mov -48(%rbp), %rbx
    movsd %xmm0, (%rbx, %rsi, 8)
    
    inc %rcx
    jmp .loop_E_j
    
.loop_E_i_next:
    inc %rax
    jmp .loop_E_i
    
.loop_E_done:
    
    # F = C * D
    xor %rax, %rax          # i (now iterates over nj)
.loop_F_i:
    cmp -16(%rbp), %rax
    jge .loop_F_done
    
    xor %rcx, %rcx          # j (now iterates over nl)
.loop_F_j:
    cmp -32(%rbp), %rcx
    jge .loop_F_i_next
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx          # k (now iterates over nm)
.loop_F_k:
    cmp -40(%rbp), %rdx
    jge .loop_F_k_done
    
    mov %rax, %rsi
    imul -40(%rbp), %rsi
    add %rdx, %rsi
    mov -80(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm1
    
    mov %rdx, %rsi
    imul -32(%rbp), %rsi
    add %rcx, %rsi
    mov -88(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_F_k
    
.loop_F_k_done:
    mov %rax, %rsi
    imul -32(%rbp), %rsi
    add %rcx, %rsi
    mov -72(%rbp), %rbx
    movsd %xmm0, (%rbx, %rsi, 8)
    
    inc %rcx
    jmp .loop_F_j
    
.loop_F_i_next:
    inc %rax
    jmp .loop_F_i
    
.loop_F_done:
    
    # G = E * F
    xor %rax, %rax          # i
.loop_G_i:
    cmp -8(%rbp), %rax
    jge .loop_G_done
    
    xor %rcx, %rcx          # j
.loop_G_j:
    cmp -32(%rbp), %rcx
    jge .loop_G_i_next
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx          # k
.loop_G_k:
    cmp -16(%rbp), %rdx
    jge .loop_G_k_done
    
    mov %rax, %rsi
    imul -16(%rbp), %rsi
    add %rdx, %rsi
    mov -48(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm1
    
    mov %rdx, %rsi
    imul -32(%rbp), %rsi
    add %rcx, %rsi
    mov -72(%rbp), %rbx
    movsd (%rbx, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rdx
    jmp .loop_G_k
    
.loop_G_k_done:
    mov %rax, %rsi
    imul -32(%rbp), %rsi
    add %rcx, %rsi
    mov -96(%rbp), %rbx
    movsd %xmm0, (%rbx, %rsi, 8)
    
    inc %rcx
    jmp .loop_G_j
    
.loop_G_i_next:
    inc %rax
    jmp .loop_G_i
    
.loop_G_done:
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
