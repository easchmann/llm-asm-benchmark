.text
.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save original arguments
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    movq %rcx, %r15          # r15 = nl
    movq %r8, %r10           # r10 = nm
    
    # Load pointers from stack (arguments passed after 6th)
    movq 16(%rbp), %rax      # A
    movq 24(%rbp), %rbx      # B
    movq 32(%rbp), %rdx      # F (output/scratch)
    movq 40(%rbp), %rcx      # C
    movq 48(%rbp), %r8       # D
    movq 56(%rbp), %r9       # G (output)
    
    # Save all pointers to stack for later use
    subq $64, %rsp
    movq %rax, 0(%rsp)       # A
    movq %rbx, 8(%rsp)       # B
    movq %rdx, 16(%rsp)      # F
    movq %rcx, 24(%rsp)      # C
    movq %r8, 32(%rsp)       # D
    movq %r9, 40(%rsp)       # G
    movq %r10, 48(%rsp)      # nm
    movq %r9, 56(%rsp)       # G again (redundant but useful)
    
    # r9 points to E (given as argument)
    movq %r9, %r9            # Keep r9 = E
    
    # ============================
    # First loop: Compute E = A*B
    # E is ni x nj
    # ============================
    xorl %ebx, %ebx          # i = 0
.L_loop_E_i:
    cmpq %r12, %rbx
    jge .L_loop_E_done
    xorl %ecx, %ecx          # j = 0
.L_loop_E_j:
    cmpq %r13, %rcx
    jge .L_loop_E_j_done
    
    # E[i*nj + j] = 0
    imulq %r13, %rbx, %rsi
    addq %rcx, %rsi
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9, %rsi, 8)
    
    # Sum over k
    xorl %edx, %edx          # k = 0
    # A offset = i*nk + k
    movq %rbx, %r8
    imulq %r14, %r8          # r8 = i*nk
    vxorpd %xmm1, %xmm1, %xmm1  # sum = 0
.L_loop_E_k:
    cmpq %r14, %rdx
    jge .L_loop_E_k_done
    # load A[i*nk + k]
    movq %r8, %rax
    addq %rdx, %rax
    movq 0(%rsp), %rsi       # A pointer
    vmovsd (%rsi, %rax, 8), %xmm2
    # load B[k*nj + j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movq 8(%rsp), %rsi       # B pointer
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_E_k
.L_loop_E_k_done:
    # store sum to E[i*nj + j]
    imulq %r13, %rbx, %rax
    addq %rcx, %rax
    vmovsd %xmm1, (%r9, %rax, 8)
    incq %rcx              # j++
    jmp .L_loop_E_j
.L_loop_E_j_done:
    incq %rbx              # i++
    jmp .L_loop_E_i
.L_loop_E_done:

    # ============================
    # Second loop: Compute F = C*D
    # F is nj x nl
    # ============================
    xorl %ebx, %ebx          # i = 0
.L_loop_F_i:
    cmpq %r13, %rbx
    jge .L_loop_F_done
    xorl %ecx, %ecx          # j = 0
.L_loop_F_j:
    cmpq %r15, %rcx
    jge .L_loop_F_j_done
    # F[i*nl + j] = 0
    imulq %r15, %rbx, %rsi
    addq %rcx, %rsi
    movq 16(%rsp), %rax      # F pointer
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rax, %rsi, 8)
    
    xorl %edx, %edx          # k = 0
    # C offset = i*nm + k
    movq %rbx, %r8
    movq 48(%rsp), %rsi      # nm
    imulq %rsi, %r8          # r8 = i*nm
    vxorpd %xmm1, %xmm1, %xmm1
.L_loop_F_k:
    movq 48(%rsp), %rsi      # nm
    cmpq %rsi, %rdx
    jge .L_loop_F_k_done
    # load C[i*nm + k]
    movq %r8, %rax
    addq %rdx, %rax
    movq 24(%rsp), %rsi      # C pointer
    vmovsd (%rsi, %rax, 8), %xmm2
    # load D[k*nl + j]
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movq 32(%rsp), %rsi      # D pointer
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_F_k
.L_loop_F_k_done:
    # store to F[i*nl + j]
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    movq 16(%rsp), %rsi      # F pointer
    vmovsd %xmm1, (%rsi, %rax, 8)
    incq %rcx
    jmp .L_loop_F_j
.L_loop_F_j_done:
    incq %rbx
    jmp .L_loop_F_i
.L_loop_F_done:

    # ============================
    # Third loop: Compute G = E*F
    # G is ni x nl
    # ============================
    xorl %ebx, %ebx          # i = 0
.L_loop_G_i:
    cmpq %r12, %rbx
    jge .L_loop_G_done
    xorl %ecx, %ecx          # j = 0
.L_loop_G_j:
    cmpq %r15, %rcx
    jge .L_loop_G_j_done
    # G[i*nl + j] = 0
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    movq 40(%rsp), %rsi      # G pointer
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi, %rax, 8)

    xorl %edx, %edx          # k = 0
    # E offset = i*nj + k
    movq %rbx, %r8
    imulq %r13, %r8          # r8 = i*nj
    vxorpd %xmm1, %xmm1, %xmm1
.L_loop_G_k:
    cmpq %r13, %rdx
    jge .L_loop_G_k_done
    # load E[i*nj + k]
    movq %r8, %rax
    addq %rdx, %rax
    vmovsd (%r9, %rax, 8), %xmm2    # E pointer
    # load F[k*nl + j]
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movq 16(%rsp), %rsi      # F pointer
    vmovsd (%rsi, %rax, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .L_loop_G_k
.L_loop_G_k_done:
    # store to G[i*nl + j]
    imulq %r15, %rbx, %rax
    addq %rcx, %rax
    movq 40(%rsp), %rsi      # G pointer
    vmovsd %xmm1, (%rsi, %rax, 8)
    incq %rcx
    jmp .L_loop_G_j
.L_loop_G_j_done:
    incq %rbx
    jmp .L_loop_G_i
.L_loop_G_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
