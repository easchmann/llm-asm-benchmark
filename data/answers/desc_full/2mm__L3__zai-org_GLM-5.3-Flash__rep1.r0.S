# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:
#   tmp = alpha * (A @ B)        (ni x nj, scratch)
#   D   = beta * D + tmp @ C     (ni x nl)
#
# Row-major layout. AVX (256-bit) vector inner loops with scalar tails.
# No AVX-512, no calls, System V AMD64 ABI, GNU/AT&T syntax.

    .text
    .globl  mm2
    .type   mm2, @function

# Register map (integer):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl (saved on stack, also r15 in phase 2)
#   r8  = tmp, r9 = A, rbx = B, r12 = C, rbp = D / rowD
#   r10 = i, r11 = k/j, r14 = tmpRow/rowT, r12 = ARow (phase 1)
#   rax = walk pointer, r13 = B row / C row walk, rcx = remainder temp,
#   r15 = row end pointer (phase 1) / nl (phase 2)
# Register map (xmm/ymm):
#   xmm3 = alpha, ymm4/xmm4 = beta broadcast, ymm2/xmm2 = current broadcast,
#   ymm0/xmm0, ymm1/xmm1, ymm6/xmm6 = scratch

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rcx                    # save nl

    # stack args: B at 64(%rsp), C at 72(%rsp), D at 80(%rsp)
    movq    64(%rsp), %rbx          # B
    vmovapd %xmm0, %xmm3            # alpha
    vbroadcastsd %xmm1, %ymm4       # beta broadcast

/* ------------------------------------------------------------------ */
/* Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]                */
/* ------------------------------------------------------------------ */
    xorl    %r10d, %r10d            # i = 0
.p1_i:
    cmpq    %rdi, %r10
    jae     .p1_done

    # tmpRow = tmp + (i*nj)*8
    movq    %r10, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r14      # r14 = tmpRow

    # ARow = A + (i*nk)*8
    movq    %r10, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r12      # r12 = ARow

    # r15 = rowEnd = tmpRow + nj*8
    movq    %rsi, %rax
    shlq    $3, %rax
    leaq    (%r14,%rax,1), %r15

    # zero tmp row
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r14, %rax
    movq    %r15, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p1z_vec
.p1z_tail:
    cmpq    %r15, %rax
    jae     .p1z_done
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    jmp     .p1z_tail
.p1z_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    movq    %r15, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p1z_vec
    jmp     .p1z_tail
.p1z_done:

    # k loop: tmp[row] += (alpha*A[i][k]) * B[k][:]
    xorl    %r11d, %r11d            # k = 0
.p1_k:
    cmpq    %rdx, %r11
    jae     .p1_kdone

    vmovsd  (%r12,%r11,8), %xmm1    # A[i][k]
    vmulpd  %xmm3, %xmm1, %xmm1     # alpha * A[i][k]
    vbroadcastsd %xmm1, %ymm2       # aa broadcast

    # r13 = Brow = B + k*nj*8
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%rbx,%rax,8), %r13

    movq    %r14, %rax              # walk tmp row
    movq    %r15, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p1j_vec
.p1j_tail:
    cmpq    %r15, %rax
    jae     .p1j_done
    vmovsd  (%r13), %xmm0
    vmovsd  (%rax), %xmm1
    vmulpd  %xmm2, %xmm0, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %r13
    jmp     .p1j_tail
.p1j_vec:
    vmovupd (%r13), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm6
    vmovupd (%rax), %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %r13
    movq    %r15, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p1j_vec
    jmp     .p1j_tail
.p1j_done:
    incq    %r11
    jmp     .p1_k
.p1_kdone:
    incq    %r10
    jmp     .p1_i
.p1_done:

/* ------------------------------------------------------------------ */
/* Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]         */
/* ------------------------------------------------------------------ */
    movq    (%rsp), %r15            # nl
    movq    72(%rsp), %r12          # C
    movq    80(%rsp), %rbp          # rowD = D
    movq    %r8, %r14               # rowT = tmp

    xorl    %r10d, %r10d            # i = 0
.p2_i:
    cmpq    %rdi, %r10
    jae     .p2_done

    # rbx = DEnd = rowD + nl*8
    movq    %r15, %rax
    shlq    $3, %rax
    leaq    (%rbp,%rax,1), %rbx

    # scale D row by beta
    movq    %rbp, %rax
    movq    %rbx, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p2s_vec
.p2s_tail:
    cmpq    %rbx, %rax
    jae     .p2s_done
    vmovsd  (%rax), %xmm0
    vmulpd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    jmp     .p2s_tail
.p2s_vec:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    movq    %rbx, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p2s_vec
    jmp     .p2s_tail
.p2s_done:

    # j loop: D[row][:] += tmp[i][j] * C[j][:]
    xorl    %r11d, %r11d            # j = 0
.p2_j:
    cmpq    %rsi, %r11
    jae     .p2_jdone

    vmovsd  (%r14,%r11,8), %xmm1    # tmp[i][j]
    vbroadcastsd %xmm1, %ymm2

    # r13 = Crow = C + j*nl*8
    movq    %r11, %r9
    imulq   %r15, %r9
    leaq    (%r12,%r9,8), %r13

    movq    %rbp, %rax              # walk D row
    movq    %rbx, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p2l_vec
.p2l_tail:
    cmpq    %rbx, %rax
    jae     .p2l_done
    vmovsd  (%r13), %xmm0
    vmovsd  (%rax), %xmm1
    vmulpd  %xmm2, %xmm0, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %r13
    jmp     .p2l_tail
.p2l_vec:
    vmovupd (%r13), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm6
    vmovupd (%rax), %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    addq    $32, %r13
    movq    %rbx, %rcx
    subq    %rax, %rcx
    cmpq    $32, %rcx
    jae     .p2l_vec
    jmp     .p2l_tail
.p2l_done:
    incq    %r11
    jmp     .p2_j
.p2_jdone:
    # advance rowD += nl*8, rowT += nj*8
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %rbp
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r14
    incq    %r10
    jmp     .p2_i
.p2_done:

    vzeroupper
    popq    %rcx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, . - mm2

    .section .note.GNU-stack,"",@progbits
