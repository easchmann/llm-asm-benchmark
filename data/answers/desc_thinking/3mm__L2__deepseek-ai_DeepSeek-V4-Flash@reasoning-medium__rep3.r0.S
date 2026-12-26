.text
.globl mm3
mm3:
    # Save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $80, %rsp          # Allocate local space for pointers

    # Save dimensions in callee-saved registers
    movq %rdi, %r12         # ni
    movq %rsi, %r13         # nj
    movq %rdx, %r14         # nk
    movq %rcx, %r15         # nl
    movq %r8, %rbx          # nm

    # Store matrices pointers in local stack slots
    movq 16(%rbp), %rax     # A
    movq %rax, 0(%rsp)
    movq 24(%rbp), %rax     # B
    movq %rax, 8(%rsp)
    movq %r9, 16(%rsp)      # E
    movq 32(%rbp), %rax     # F
    movq %rax, 24(%rsp)
    movq 40(%rbp), %rax     # C
    movq %rax, 32(%rsp)
    movq 48(%rbp), %rax     # D
    movq %rax, 40(%rsp)
    movq 56(%rbp), %rax     # G
    movq %rax, 48(%rsp)

    # ===== Compute E = A * B =====
    # rdi = i, rsi = j, rcx = k
    movq $0, %rdi           # i = 0
.L_E_outer_i:
    cmpq %r12, %rdi
    jge .L_E_done
    movq $0, %rsi           # j = 0
.L_E_inner_j:
    cmpq %r13, %rsi
    jge .L_E_next_i
    xorpd %xmm0, %xmm0      # sum = 0.0
    movq $0, %rcx           # k = 0
.L_E_inner_k:
    cmpq %r14, %rcx
    jge .L_E_store
    # A[i][k] = (i*nk + k)
    movq %rdi, %rdx
    imulq %r14, %rdx
    addq %rcx, %rdx
    movq 0(%rsp), %rax
    movsd (%rax,%rdx,8), %xmm1
    # B[k][j] = (k*nj + j)
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rsi, %rdx
    movq 8(%rsp), %rax
    movsd (%rax,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .L_E_inner_k
.L_E_store:
    # E[i][j] = (i*nj + j)
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movq 16(%rsp), %rdx
    movsd %xmm0, (%rdx,%rax,8)
    incq %rsi
    jmp .L_E_inner_j
.L_E_next_i:
    incq %rdi
    jmp .L_E_outer_i
.L_E_done:

    # ===== Compute F = C * D =====
    # rdi = j, rsi = l, rdx = m
    movq $0, %rdi           # j = 0
.L_F_outer_j:
    cmpq %r13, %rdi
    jge .L_F_done
    movq $0, %rsi           # l = 0
.L_F_inner_l:
    cmpq %r15, %rsi
    jge .L_F_next_j
    xorpd %xmm0, %xmm0      # sum = 0.0
    movq $0, %rdx           # m = 0
.L_F_inner_m:
    cmpq %rbx, %rdx
    jge .L_F_store
    # C[j][m] = (j*nm + m)
    movq %rdi, %rcx
    imulq %rbx, %rcx
    addq %rdx, %rcx
    movq 32(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm1
    # D[m][l] = (m*nl + l)
    movq %rdx, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    movq 40(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_F_inner_m
.L_F_store:
    # F[j][l] = (j*nl + l)
    movq %rdi, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    movq 24(%rsp), %rax
    movsd %xmm0, (%rax,%rcx,8)
    incq %rsi
    jmp .L_F_inner_l
.L_F_next_j:
    incq %rdi
    jmp .L_F_outer_j
.L_F_done:

    # ===== Compute G = E * F =====
    # rdi = i, rsi = l, rdx = j
    movq $0, %rdi           # i = 0
.L_G_outer_i:
    cmpq %r12, %rdi
    jge .L_G_done
    movq $0, %rsi           # l = 0
.L_G_inner_l:
    cmpq %r15, %rsi
    jge .L_G_next_i
    xorpd %xmm0, %xmm0      # sum = 0.0
    movq $0, %rdx           # j = 0
.L_G_inner_j:
    cmpq %r13, %rdx
    jge .L_G_store
    # E[i][j] = (i*nj + j)
    movq %rdi, %rcx
    imulq %r13, %rcx
    addq %rdx, %rcx
    movq 16(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm1
    # F[j][l] = (j*nl + l)
    movq %rdx, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    movq 24(%rsp), %rax
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .L_G_inner_j
.L_G_store:
    # G[i][l] = (i*nl + l)
    movq %rdi, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    movq 48(%rsp), %rax
    movsd %xmm0, (%rax,%rcx,8)
    incq %rsi
    jmp .L_G_inner_l
.L_G_next_i:
    incq %rdi
    jmp .L_G_outer_i
.L_G_done:

    # Epilogue
    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
