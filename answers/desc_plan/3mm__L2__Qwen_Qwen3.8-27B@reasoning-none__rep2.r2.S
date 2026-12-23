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
    subq $0, %rsp

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    # But after pushes, [rsp] = r15, so args are at higher offsets

    # Let's use rbp-relative
    # [rbp+8]=ret, [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G

    movq %rdi, -8(%rbp)    # ni
    movq %rsi, -16(%rbp)   # nj
    movq %rdx, -24(%rbp)   # nk
    movq %rcx, -32(%rbp)   # nl
    movq %r8, -40(%rbp)    # nm
    movq %r9, -48(%rbp)    # E
    movq 16(%rbp), -56(%rbp)  # A
    movq 24(%rbp), -64(%rbp)  # B
    movq 32(%rbp), -72(%rbp)  # F
    movq 40(%rbp), -80(%rbp)  # C
    movq 48(%rbp), -88(%rbp)  # D
    movq 56(%rbp), -96(%rbp)  # G

    # Now compute E = A * B
    # i loop
    xorq %r15, %r15   # i = 0
.L_e_i:
    cmpq -8(%rbp), %r15
    jge .L_e_done
    # j loop
    xorq %r14, %r14   # j = 0
.L_e_j:
    cmpq -16(%rbp), %r14
    jge .L_e_i_next
    # k loop
    xorq %r13, %r13   # k = 0
    xorpd %xmm0       # sum = 0.0
.L_e_k:
    cmpq -24(%rbp), %r13
    jge .L_e_store
    # A[i][k]
    movq %r15, %rax
    imulq -24(%rbp), %rax
    addq %r13, %rax
    leaq (%rax,8*0), %rax
    leaq -56(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # B[k][j]
    movq %r13, %rax
    imulq -16(%rbp), %rax
    addq %r14, %rax
    leaq -64(%rbp), %rcx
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
    leaq -48(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    jmp .L_e_j
.L_e_i_next:
    incq %r15
    jmp .L_e_i
.L_e_done:
    # Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    xorq %r15, %r15   # i = 0 (i from 0 to nj)
.L_f_i:
    cmpq -16(%rbp), %r15
    jge .L_f_done
    xorq %r14, %r14   # j = 0 (j from 0 to nl)
.L_f_j:
    cmpq -32(%rbp), %r14
    jge .L_f_i_next
    xorq %r13, %r13   # k = 0 (k from 0 to nm)
    xorpd %xmm0       # sum = 0.0
.L_f_k:
    cmpq -40(%rbp), %r13
    jge .L_f_store
    # C[i][k]
    movq %r15, %rax
    imulq -40(%rbp), %rax
    addq %r13, %rax
    leaq -80(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # D[k][j]
    movq %r13, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    leaq -88(%rbp), %rcx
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
    leaq -72(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd %xmm0, (%rax)
    incq %r14
    jmp .L_f_j
.L_f_i_next:
    incq %r15
    jmp .L_f_i
.L_f_done:
    # Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    xorq %r15, %r15   # i = 0 (i from 0 to ni)
.L_g_i:
    cmpq -8(%rbp), %r15
    jge .L_g_done
    xorq %r14, %r14   # j = 0 (j from 0 to nl)
.L_g_j:
    cmpq -32(%rbp), %r14
    jge .L_g_i_next
    xorq %r13, %r13   # k = 0 (k from 0 to nj)
    xorpd %xmm0       # sum = 0.0
.L_g_k:
    cmpq -16(%rbp), %r13
    jge .L_g_store
    # E[i][k]
    movq %r15, %rax
    imulq -16(%rbp), %rax
    addq %r13, %rax
    leaq -48(%rbp), %rcx
    leaq (%rcx,%rax,8), %rax
    movsd (%rax), %xmm1
    # F[k][j]
    movq %r13, %rax
    imulq -32(%rbp), %rax
    addq %r14, %rax
    leaq -72(%rbp), %rcx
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
    leaq -96(%rbp), %rcx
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
