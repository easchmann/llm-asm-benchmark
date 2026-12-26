    .text
    .globl mm3
    .type mm3, @function
    .section .note.GNU-stack, "", @progbits

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (after push):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args (relative to original rsp before our pushes):
    #   A = [rsp+32]  (after 5 pushes of 8 bytes = 40, plus 8 for ret = 48? Let me recalc)
    # Actually: after push rbp, rsp = old_rsp - 8
    # After push rbx..r15: rsp = old_rsp - 8 - 5*8 = old_rsp - 48
    # The arguments passed by caller are at old_rsp+8, old_rsp+16, etc.
    # So relative to current rsp (which is old_rsp-48):
    #   A is at [rsp + 48 + 8] = [rsp+56]? No...
    # Let me just save all args to local vars on stack.

    movq %rdi, -8(%rbp)    # ni
    movq %rsi, -16(%rbp)   # nj
    movq %rdx, -24(%rbp)   # nk
    movq %rcx, -32(%rbp)   # nl
    movq %r8, -40(%rbp)    # nm
    movq %r9, -48(%rbp)    # E ptr

    # Load stack args. The return address is at [rbp].
    # Arguments passed on stack by caller (7th through 12th args) are at:
    # [rbp+8], [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48]
    movq 8(%rbp), -56(%rbp)   # A ptr
    movq 16(%rbp), -64(%rbp)  # B ptr
    movq 24(%rbp), -72(%rbp)  # F ptr
    movq 32(%rbp), -80(%rbp)  # C ptr
    movq 40(%rbp), -88(%rbp)  # D ptr
    movq 48(%rbp), -96(%rbp)  # G ptr

    # ---- Compute E = A * B ----
    # E is ni x nj, A is ni x nk, B is nk x nj
    xorq %r15, %r15        # i = 0
.L_e_i:
    cmpq -8(%rbp), %r15    # i < ni?
    jge .L_e_done
    xorq %r14, %r14        # j = 0
.L_e_j:
    cmpq -16(%rbp), %r14   # j < nj?
    jge .L_e_i_next
    xorq %r13, %r13        # k = 0
    xorpd %xmm0, %xmm0     # sum = 0.0
.L_e_k:
    cmpq -24(%rbp), %r13   # k < nk?
    jge .L_e_store
    # A[i][k]
    movq %r15, %rax
    imulq -24(%rbp), %rax
    addq %r13, %rax
    movq -56(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # B[k][j]
    movq %r13, %rax
    imulq -16(%rbp), %rax
    addq %r14, %rax
    movq -64(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .L_e_k
.L_e_store:
    # E[i][j] = sum
    movq %r15, %rax
    imulq -16(%rbp), %rax
    addq %r14, %rax
    movq -48(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    jmp .L_e_j
.L_e_i_next:
    incq %r15
    jmp .L_e_i
.L_e_done:

    # ---- Compute F = C * D ----
    # F is nj x nl, C is nj x nm, D is nm x nl
    xorq %r15, %r15        # i = 0
.L_f_i:
    cmpq -16(%rbp), %r15   # i < nj?
    jge .L_f_done
    xorq %r14, %r14        # j = 0
.L_f_j:
    cmpq -32(%rbp), %r14   # j < nl?
    jge .L_f_i_next
    xorq %r13, %r13        # k = 0
    xorpd %xmm0, %xmm0     # sum = 0.0
.L_f_k:
    cmpq -40(%rbp), %r13   # k < nm?
    jge .L_f_store
    # C[i][k]
    movq %r15, %rax
    imulq -40(%rbp), %rax
    addq %r13, %rax
    movq -80(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # D[k][j]
    movq %r13, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    movq -88(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .L_f_k
.L_f_store:
    # F[i][j] = sum
    movq %r15, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    movq -72(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    jmp .L_f_j
.L_f_i_next:
    incq %r15
    jmp .L_f_i
.L_f_done:

    # ---- Compute G = E * F ----
    # G is ni x nl, E is ni x nj, F is nj x nl
    xorq %r15, %r15        # i = 0
.L_g_i:
    cmpq -8(%rbp), %r15    # i < ni?
    jge .L_g_done
    xorq %r14, %r14        # j = 0
.L_g_j:
    cmpq -32(%rbp), %r14   # j < nl?
    jge .L_g_i_next
    xorq %r13, %r13        # k = 0
    xorpd %xmm0, %xmm0     # sum = 0.0
.L_g_k:
    cmpq -16(%rbp), %r13   # k < nj?
    jge .L_g_store
    # E[i][k]
    movq %r15, %rax
    imulq -16(%rbp), %rax
    addq %r13, %rax
    movq -48(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # F[k][j]
    movq %r13, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    movq -72(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r13
    jmp .L_g_k
.L_g_store:
    # G[i][j] = sum
    movq %r15, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    movq -96(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    jmp .L_g_j
.L_g_i_next:
    incq %r15
    jmp .L_g_i
.L_g_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .note.GNU-stack, "", @progbits
