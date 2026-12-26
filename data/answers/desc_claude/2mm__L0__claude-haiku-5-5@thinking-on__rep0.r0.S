# mm2: tmp = alpha * A * B; D = D * beta + tmp * C
# x86-64 System V, GNU as, AT&T syntax. SSE2 only (no FMA, no calls).
#
# Arguments:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, stack: B (56(%rsp)), C (64(%rsp)), D (72(%rsp))
#   (offsets after six pushes)
#
# Loop orders are chosen so each element is accumulated in the same
# order as the reference (k increasing, products formed as
# (alpha*A)*B and tmp*C), so results match bit-for-bit.

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %r10          # B

    # ------------------------------------------------------------
    # Phase 1: tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
    # ------------------------------------------------------------
    xor %r11, %r11              # i = 0
.L1_i:
    cmp %rdi, %r11
    jge .L1_done

    mov %r11, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r15      # r15 = &tmp[i][0]

    # zero tmp row
    pxor %xmm2, %xmm2
    xor %r13, %r13
.L1_z:
    cmp %rsi, %r13
    jge .L1_zd
    movsd %xmm2, (%r15,%r13,8)
    inc %r13
    jmp .L1_z
.L1_zd:

    xor %r12, %r12              # k = 0
.L1_k:
    cmp %rdx, %r12
    jge .L1_kd

    mov %r11, %rax
    imul %rdx, %rax
    add %r12, %rax              # i*nk + k
    movsd (%r9,%rax,8), %xmm3
    mulsd %xmm0, %xmm3          # xmm3 = alpha * A[i][k]
    unpcklpd %xmm3, %xmm3       # broadcast

    mov %r12, %rax
    imul %rsi, %rax
    lea (%r10,%rax,8), %rbx     # rbx = &B[k][0]

    xor %r13, %r13              # j = 0
.L1_jp:
    lea 2(%r13), %rax
    cmp %rsi, %rax
    jg .L1_jt
    movupd (%rbx,%r13,8), %xmm4
    mulpd %xmm3, %xmm4
    movupd (%r15,%r13,8), %xmm5
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r15,%r13,8)
    add $2, %r13
    jmp .L1_jp
.L1_jt:
    cmp %rsi, %r13
    jge .L1_jd
    movsd (%rbx,%r13,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%r15,%r13,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r15,%r13,8)
    inc %r13
    jmp .L1_jt
.L1_jd:
    inc %r12
    jmp .L1_k
.L1_kd:
    inc %r11
    jmp .L1_i
.L1_done:

    # ------------------------------------------------------------
    # Phase 2: D[i][j] = (D[i][j]*beta) + sum_k tmp[i][k] * C[k][j]
    # ------------------------------------------------------------
    mov 64(%rsp), %r10          # C
    mov 72(%rsp), %r9           # D
    unpcklpd %xmm1, %xmm1       # broadcast beta

    xor %r11, %r11              # i = 0
.L2_i:
    cmp %rdi, %r11
    jge .L2_done

    mov %r11, %rax
    imul %rcx, %rax
    lea (%r9,%rax,8), %r14      # r14 = &D[i][0]

    mov %r11, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r15      # r15 = &tmp[i][0]

    # D row *= beta
    xor %r13, %r13
.L2_sp:
    lea 2(%r13), %rax
    cmp %rcx, %rax
    jg .L2_st
    movupd (%r14,%r13,8), %xmm4
    mulpd %xmm1, %xmm4
    movupd %xmm4, (%r14,%r13,8)
    add $2, %r13
    jmp .L2_sp
.L2_st:
    cmp %rcx, %r13
    jge .L2_sd
    movsd (%r14,%r13,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%r13,8)
    inc %r13
    jmp .L2_st
.L2_sd:

    xor %r12, %r12              # k = 0
.L2_k:
    cmp %rsi, %r12
    jge .L2_kd

    movsd (%r15,%r12,8), %xmm3
    unpcklpd %xmm3, %xmm3       # broadcast tmp[i][k]

    mov %r12, %rax
    imul %rcx, %rax
    lea (%r10,%rax,8), %rbx     # rbx = &C[k][0]

    xor %r13, %r13              # j = 0
.L2_jp:
    lea 2(%r13), %rax
    cmp %rcx, %rax
    jg .L2_jt
    movupd (%rbx,%r13,8), %xmm4
    mulpd %xmm3, %xmm4
    movupd (%r14,%r13,8), %xmm5
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r14,%r13,8)
    add $2, %r13
    jmp .L2_jp
.L2_jt:
    cmp %rcx, %r13
    jge .L2_jd
    movsd (%rbx,%r13,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%r14,%r13,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r14,%r13,8)
    inc %r13
    jmp .L2_jt
.L2_jd:
    inc %r12
    jmp .L2_k
.L2_kd:
    inc %r11
    jmp .L2_i
.L2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
