    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    movq %rsp, %rbp
    subq $120, %rsp

    # Save arguments in local stack
    movq %rdi, -8(%rbp)     # ni
    movq %rsi, -16(%rbp)    # nj
    movq %rdx, -24(%rbp)    # nk
    movq %rcx, -32(%rbp)    # nl
    movq %r8, -40(%rbp)     # nm
    movq %r9, -48(%rbp)     # E pointer

    # Load stack arguments
    movq 16(%rbp), %rax     # A
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax     # B
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax     # F
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax     # C
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax     # D
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax     # G
    movq %rax, -96(%rbp)

    # ============  Compute E = A * B  (ni x nj) ============
    movq -8(%rbp), %r12     # ni
    movq -16(%rbp), %r13    # nj
    movq -24(%rbp), %r14    # nk

    movq $0, %r9            # i = 0
.E_loop_i:
    cmpq %r12, %r9
    jge .E_loop_i_end

    movq $0, %r10           # j = 0
.E_loop_j:
    cmpq %r13, %r10
    jge .E_loop_j_end

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    movq $0, %r11           # k = 0
.E_loop_k:
    cmpq %r14, %r11
    jge .E_loop_k_end

    # A[i*nk + k]
    movq %r9, %rax
    imulq %r14, %rax
    addq %r11, %rax
    shlq $3, %rax
    movq -56(%rbp), %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    # B[k*nj + j]
    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq -64(%rbp), %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .E_loop_k
.E_loop_k_end:

    # E[i*nj + j] = sum
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq -48(%rbp), %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %r10
    jmp .E_loop_j
.E_loop_j_end:

    incq %r9
    jmp .E_loop_i
.E_loop_i_end:

    # ============  Compute F = C * D  (nj x nl) ============
    movq -16(%rbp), %r13    # nj
    movq -32(%rbp), %r15    # nl
    movq -40(%rbp), %rbx    # nm

    movq -72(%rbp), %rdi    # F pointer
    movq -80(%rbp), %rsi    # C pointer
    movq -88(%rbp), %rdx    # D pointer

    movq $0, %r9            # i = 0 (over nj)
.F_loop_i:
    cmpq %r13, %r9
    jge .F_loop_i_end

    movq $0, %r10           # j = 0 (over nl)
.F_loop_j:
    cmpq %r15, %r10
    jge .F_loop_j_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r11           # k = 0 (over nm)
.F_loop_k:
    cmpq %rbx, %r11
    jge .F_loop_k_end

    # C[i*nm + k]
    movq %r9, %rax
    imulq %rbx, %rax
    addq %r11, %rax
    shlq $3, %rax
    movq %rsi, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    # D[k*nl + j]
    movq %r11, %rax
    imulq %r15, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %rdx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .F_loop_k
.F_loop_k_end:

    # F[i*nl + j] = sum
    movq %r9, %rax
    imulq %r15, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %rdi, %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %r10
    jmp .F_loop_j
.F_loop_j_end:

    incq %r9
    jmp .F_loop_i
.F_loop_i_end:

    # ============  Compute G = E * F  (ni x nl) ============
    movq -8(%rbp), %r12     # ni
    movq -32(%rbp), %r15    # nl
    movq -16(%rbp), %r13    # nj

    movq -96(%rbp), %rcx    # G pointer
    movq -72(%rbp), %rdx    # F pointer

    movq $0, %r9            # i = 0
.G_loop_i:
    cmpq %r12, %r9
    jge .G_loop_i_end

    movq $0, %r10           # j = 0
.G_loop_j:
    cmpq %r15, %r10
    jge .G_loop_j_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r11           # k = 0 (over nj)
.G_loop_k:
    cmpq %r13, %r11
    jge .G_loop_k_end

    # E[i*nj + k]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    shlq $3, %rax
    movq -48(%rbp), %rsi
    addq %rax, %rsi
    movsd (%rsi), %xmm1

    # F[k*nl + j]
    movq %r11, %rax
    imulq %r15, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %rdx, %rsi
    addq %rax, %rsi
    movsd (%rsi), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .G_loop_k
.G_loop_k_end:

    # G[i*nl + j] = sum
    movq %r9, %rax
    imulq %r15, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %rcx, %rsi
    addq %rax, %rsi
    movsd %xmm0, (%rsi)

    incq %r10
    jmp .G_loop_j
.G_loop_j_end:

    incq %r9
    jmp .G_loop_i
.G_loop_i_end:

    # Restore callee-saved registers and return
    addq $120, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size mm3, .-mm3
