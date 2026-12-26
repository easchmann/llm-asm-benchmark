.text
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save sizes in callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r15          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %rbx           # nm

    # Load E, A, B (pointers)
    # E is in r9
    movq 16(%rbp), %r10      # A
    movq 24(%rbp), %r11      # B

    # ------------------------------------------------------------------
    # Compute E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # ------------------------------------------------------------------
    xorl %r8d, %r8d          # i = 0
.L_E_i:
    cmpq %r12, %r8
    jae .L_E_done
    xorl %ecx, %ecx          # j = 0
.L_E_j:
    cmpq %r15, %rcx
    jae .L_E_j_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %edi, %edi          # k = 0
.L_E_k:
    cmpq %r13, %rdi
    jae .L_E_k_done

    # A[i*nk + k]
    movq %r8, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    movsd (%r10,%rax,8), %xmm1

    # B[k*nj + j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movsd (%r11,%rax,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdi
    jmp .L_E_k
.L_E_k_done:
    # E[i*nj + j] = sum
    movq %r8, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r9,%rax,8)

    incq %rcx
    jmp .L_E_j
.L_E_j_next_i:
    incq %r8
    jmp .L_E_i
.L_E_done:

    # ------------------------------------------------------------------
    # Load pointers for F, C, D
    # ------------------------------------------------------------------
    movq 32(%rbp), %rsi      # F
    movq 40(%rbp), %r8       # C
    movq 48(%rbp), %rdi      # D

    # ------------------------------------------------------------------
    # Compute F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------------
    xorl %r10d, %r10d        # i = 0
.L_F_i:
    cmpq %r15, %r10          # i < nj
    jae .L_F_done
    xorl %r11d, %r11d        # j = 0
.L_F_j:
    cmpq %r14, %r11          # j < nl
    jae .L_F_j_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %ecx, %ecx          # m = 0
.L_F_m:
    cmpq %rbx, %rcx          # m < nm
    jae .L_F_m_done

    # C[i*nm + m]
    movq %r10, %rax
    imulq %rbx, %rax
    addq %rcx, %rax
    movsd (%r8,%rax,8), %xmm1

    # D[m*nl + j]
    movq %rcx, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd (%rdi,%rax,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    jmp .L_F_m
.L_F_m_done:
    # F[i*nl + j] = sum
    movq %r10, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd %xmm0, (%rsi,%rax,8)

    incq %r11
    jmp .L_F_j
.L_F_j_next_i:
    incq %r10
    jmp .L_F_i
.L_F_done:

    # ------------------------------------------------------------------
    # Load G pointer
    # ------------------------------------------------------------------
    movq 56(%rbp), %rdx      # G

    # ------------------------------------------------------------------
    # Compute G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------------
    xorl %r10d, %r10d        # i = 0
.L_G_i:
    cmpq %r12, %r10
    jae .L_G_done
    xorl %r11d, %r11d        # j = 0
.L_G_j:
    cmpq %r14, %r11
    jae .L_G_j_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %r8d, %r8d          # p = 0
.L_G_p:
    cmpq %r15, %r8
    jae .L_G_p_done

    # E[i*nj + p]
    movq %r10, %rax
    imulq %r15, %rax
    addq %r8, %rax
    movsd (%r9,%rax,8), %xmm1

    # F[p*nl + j]
    movq %r8, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %r8
    jmp .L_G_p
.L_G_p_done:
    # G[i*nl + j] = sum
    movq %r10, %rax
    imulq %r14, %rax
    addq %r11, %rax
    movsd %xmm0, (%rdx,%rax,8)

    incq %r11
    jmp .L_G_j
.L_G_j_next_i:
    incq %r10
    jmp .L_G_i
.L_G_done:

    # Cleanup and return
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
