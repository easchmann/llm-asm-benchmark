# mm2: tmp = alpha * (A * B);  D = beta * D + tmp * C
# x86-64 System V, GNU as, AT&T syntax. SSE2 scalar double ops only.
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D   (at entry)

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    pushq %rbx
    pushq %r12
    pushq %r14
    pushq %r15

    # After 4 pushes, the stack arguments are at 40, 48, 56(%rsp).
    movq 40(%rsp), %r14            # r14 = B
    movq 48(%rsp), %r15            # r15 = C
    movq 56(%rsp), %rbx            # rbx = D

    # ------------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    #   A: ni x nk (r9), B: nk x nj (r14), tmp: ni x nj (r8)
    # ------------------------------------------------------------
    xorq %r10, %r10                # i = 0
.L1_i:
    cmpq %rdi, %r10
    jge  .L1_done

    xorq %r11, %r11                # j = 0
.L1_j:
    cmpq %rsi, %r11
    jge  .L1_i_next

    xorpd %xmm2, %xmm2             # acc = 0
    xorq %r12, %r12                # k = 0
.L1_k:
    cmpq %rdx, %r12
    jge  .L1_k_done

    # xmm3 = A[i*nk + k]
    movq %r10, %rax
    imulq %rdx, %rax
    addq %r12, %rax
    movsd (%r9,%rax,8), %xmm3

    # xmm4 = B[k*nj + j]
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd (%r14,%rax,8), %xmm4

    mulsd %xmm3, %xmm4             # xmm4 = A * B
    addsd %xmm4, %xmm2             # acc += xmm4

    incq %r12
    jmp  .L1_k

.L1_k_done:
    mulsd %xmm0, %xmm2             # acc *= alpha

    # tmp[i*nj + j] = acc
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r11, %rax
    movsd %xmm2, (%r8,%rax,8)

    incq %r11
    jmp  .L1_j

.L1_i_next:
    incq %r10
    jmp  .L1_i

.L1_done:

    # ------------------------------------------------------------
    # Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    #   tmp: ni x nj (r8), C: nj x nl (r15), D: ni x nl (rbx)
    # ------------------------------------------------------------
    xorq %r10, %r10                # i = 0
.L2_i:
    cmpq %rdi, %r10
    jge  .L2_done

    xorq %r11, %r11                # l = 0
.L2_l:
    cmpq %rcx, %r11
    jge  .L2_i_next

    xorpd %xmm2, %xmm2             # acc = 0
    xorq %r12, %r12                # j = 0
.L2_j:
    cmpq %rsi, %r12
    jge  .L2_j_done

    # xmm3 = tmp[i*nj + j]
    movq %r10, %rax
    imulq %rsi, %rax
    addq %r12, %rax
    movsd (%r8,%rax,8), %xmm3

    # xmm4 = C[j*nl + l]
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd (%r15,%rax,8), %xmm4

    mulsd %xmm3, %xmm4             # xmm4 = tmp * C
    addsd %xmm4, %xmm2             # acc += xmm4

    incq %r12
    jmp  .L2_j

.L2_j_done:
    # xmm5 = D[i*nl + l]
    movq %r10, %rax
    imulq %rcx, %rax
    addq %r11, %rax
    movsd (%rbx,%rax,8), %xmm5

    mulsd %xmm1, %xmm5             # D *= beta
    addsd %xmm2, %xmm5             # D += acc
    movsd %xmm5, (%rbx,%rax,8)

    incq %r11
    jmp  .L2_l

.L2_i_next:
    incq %r10
    jmp  .L2_i

.L2_done:
    popq %r15
    popq %r14
    popq %r12
    popq %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
