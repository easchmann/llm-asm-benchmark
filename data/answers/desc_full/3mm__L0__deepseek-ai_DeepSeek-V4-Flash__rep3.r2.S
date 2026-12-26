.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments in callee-saved registers (since we restore them at end)
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %rbx          # nl
    movq %r8, %r15           # nm
    
    # Stack arguments (after 8 byte ret + 8 byte saved rbp + 40 bytes saved regs = 56)
    movq 56(%rbp), %rax      # A
    movq %rax, -8(%rbp)
    movq 64(%rbp), %rax      # B
    movq %rax, -16(%rbp)
    movq 72(%rbp), %rax      # F
    movq %rax, -24(%rbp)
    movq 80(%rbp), %rax      # C
    movq %rax, -32(%rbp)
    movq 88(%rbp), %rax      # D
    movq %rax, -40(%rbp)
    movq 96(%rbp), %rax      # G
    movq %rax, -48(%rbp)
    
    # ---- First product: E = A * B  (ni x nj) ----
    xorq %r8, %r8            # i = 0
.L_first_i:
    cmpq %r12, %r8
    jge .L_first_done
    xorq %r9, %r9            # j = 0
.L_first_j:
    cmpq %r13, %r9
    jge .L_first_next_i
    
    # E[i*nj + j] = 0
    movq %r9, %rax
    movq %r13, %rcx
    imulq %r8, %rax          # i*nj
    addq %r9, %rax           # i*nj + j
    movq 16(%rbp), %rdi      # E
    leaq (%rdi,%rax,8), %r10
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)
    
    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1
    
    # A + i*nk
    movq -8(%rbp), %r11
    movq %r8, %rax
    imulq %r14, %rax         # i*nk
    leaq (%r11,%rax,8), %rsi
    
    # B + j (we need k*nj + j)
    movq -16(%rbp), %rdx
    addq %r9, %rdx           # B + j
    
.L_first_k:
    cmpq %r14, %rcx
    jge .L_first_k_done
    
    movsd (%rsi,%rcx,8), %xmm2    # A[i][k]
    
    # B[k][j] = B + k*nj + j
    movq %rcx, %rax
    imulq %r13, %rax         # k*nj
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rcx
    jmp .L_first_k
    
.L_first_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_first_j
    
.L_first_next_i:
    incq %r8
    jmp .L_first_i
.L_first_done:

    # ---- Second product: F = C * D  (nj x nl) ----
    xorq %r8, %r8            # i = 0
.L_second_i:
    cmpq %r13, %r8
    jge .L_second_done
    xorq %r9, %r9            # j = 0
.L_second_j:
    cmpq %rbx, %r9
    jge .L_second_next_i
    
    # F[i*nl + j] = 0
    movq %r9, %rax
    movq %rbx, %rcx
    imulq %r8, %rax          # i*nl
    addq %r9, %rax           # i*nl + j
    movq -24(%rbp), %rdi     # F
    leaq (%rdi,%rax,8), %r10
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)
    
    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1
    
    # C + i*nm
    movq -32(%rbp), %r11
    movq %r8, %rax
    imulq %r15, %rax         # i*nm
    leaq (%r11,%rax,8), %rsi
    
    # D + j (we need k*nl + j)
    movq -40(%rbp), %rdx
    addq %r9, %rdx           # D + j
    
.L_second_k:
    cmpq %r15, %rcx
    jge .L_second_k_done
    
    movsd (%rsi,%rcx,8), %xmm2    # C[i][k]
    
    # D[k][j] = D + k*nl + j
    movq %rcx, %rax
    imulq %rbx, %rax         # k*nl
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rcx
    jmp .L_second_k
    
.L_second_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_second_j
    
.L_second_next_i:
    incq %r8
    jmp .L_second_i
.L_second_done:

    # ---- Third product: G = E * F  (ni x nl) ----
    xorq %r8, %r8            # i = 0
.L_third_i:
    cmpq %r12, %r8
    jge .L_third_done
    xorq %r9, %r9            # j = 0
.L_third_j:
    cmpq %rbx, %r9
    jge .L_third_next_i
    
    # G[i*nl + j] = 0
    movq %r9, %rax
    movq %rbx, %rcx
    imulq %r8, %rax          # i*nl
    addq %r9, %rax           # i*nl + j
    movq -48(%rbp), %rdi     # G
    leaq (%rdi,%rax,8), %r10
    
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)
    
    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1
    
    # E + i*nj
    movq 16(%rbp), %r11
    movq %r8, %rax
    imulq %r13, %rax         # i*nj
    leaq (%r11,%rax,8), %rsi
    
    # F + j (we need k*nl + j)
    movq -24(%rbp), %rdx
    addq %r9, %rdx           # F + j
    
.L_third_k:
    cmpq %r13, %rcx
    jge .L_third_k_done
    
    movsd (%rsi,%rcx,8), %xmm2    # E[i][k]
    
    # F[k][j] = F + k*nl + j
    movq %rcx, %rax
    imulq %rbx, %rax         # k*nl
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rcx
    jmp .L_third_k
    
.L_third_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_third_j
    
.L_third_next_i:
    incq %r8
    jmp .L_third_i
.L_third_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
