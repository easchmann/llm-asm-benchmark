# mm2 - PolyBench-style 2 matrix multiplications:
#   tmp = alpha * A * B   (ni x nk x nj)
#   D   = beta * D + tmp * C   (ni x nj x nl)
#
# System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D   (on entry)

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # After 6 pushes (48 bytes):
    #   [rsp+56] = B, [rsp+64] = C, [rsp+72] = D

    # ---------------------------------------------------------------
    # Persistent setup
    # ---------------------------------------------------------------
    movq    56(%rsp), %rbx          # rbx = B base (phase 1)
    leaq    (,%rsi,8), %r14         # r14 = 8*nj  (row stride of B and tmp)
    leaq    (,%rdx,8), %r15         # r15 = 8*nk  (row stride of A)
    movq    %rsi, %r12
    andq    $-4, %r12               # r12 = nj4 = nj & ~3 (vector bound)
    vbroadcastsd %xmm0, %ymm8       # ymm8 = {alpha,alpha,alpha,alpha}
    vbroadcastsd %xmm1, %ymm9       # ymm9 = {beta,beta,beta,beta}
    movq    %r8, %r10               # r10 = tmpRow = tmp
    movq    %r9, %r11               # r11 = ARow = A  (r9 reused as j counter)
    xorl    %ebp, %ebp              # rbp = i = 0

    # ===============================================================
    # PHASE 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    # ===============================================================
.Lp1_outer:
    cmpq    %rdi, %rbp
    jge     .Lp2_setup

    # (a) zero tmp row i
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %r9d, %r9d              # j = 0
.Lp1_zero_vec:
    cmpq    %r12, %r9
    jge     .Lp1_zero_scalar
    vmovupd %ymm3, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq    %rsi, %r9
    jge     .Lp1_zero_done
    vmovsd  %xmm3, (%r10,%r9,8)
    addq    $1, %r9
    jmp     .Lp1_zero_scalar
.Lp1_zero_done:

    # (b) for k: tmp[i][:] += A[i][k] * B[k][:]
    movq    %rbx, %r13              # r13 = BRow = B
    xorl    %eax, %eax              # rax = k = 0
.Lp1_k:
    cmpq    %rdx, %rax
    jge     .Lp1_scale
    vbroadcastsd (%r11,%rax,8), %ymm2   # ymm2 = A[i][k] in all 4 lanes
    xorl    %r9d, %r9d              # j = 0
.Lp1_j_vec:
    cmpq    %r12, %r9
    jge     .Lp1_j_scalar
    vmulpd  (%r13,%r9,8), %ymm2, %ymm3
    vaddpd  (%r10,%r9,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lp1_j_vec
.Lp1_j_scalar:
    cmpq    %rsi, %r9
    jge     .Lp1_j_done
    vmovsd  (%r13,%r9,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r10,%r9,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r9,8)
    addq    $1, %r9
    jmp     .Lp1_j_scalar
.Lp1_j_done:
    addq    %r14, %r13              # BRow += 8*nj (next row of B)
    addq    $1, %rax
    jmp     .Lp1_k

    # (c) scale finished tmp row by alpha
.Lp1_scale:
    xorl    %r9d, %r9d              # j = 0
.Lp1_scale_vec:
    cmpq    %r12, %r9
    jge     .Lp1_scale_scalar
    vmulpd  (%r10,%r9,8), %ymm8, %ymm3
    vmovupd %ymm3, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lp1_scale_vec
.Lp1_scale_scalar:
    cmpq    %rsi, %r9
    jge     .Lp1_scale_done
    vmovsd  (%r10,%r9,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r9,8)
    addq    $1, %r9
    jmp     .Lp1_scale_scalar
.Lp1_scale_done:

    # (d) advance to next i
    addq    %r14, %r10              # tmpRow += 8*nj
    addq    %r15, %r11              # ARow   += 8*nk
    addq    $1, %rbp
    jmp     .Lp1_outer

    # ===============================================================
    # PHASE 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    # ===============================================================
.Lp2_setup:
    movq    64(%rsp), %r12          # r12 = C base
    movq    72(%rsp), %r13          # r13 = D base
    movq    %r14, %r15              # r15 = 8*nj (tmp row stride)
    leaq    (,%rcx,8), %r14         # r14 = 8*nl (row stride of C and D)
    movq    %rcx, %rdx
    andq    $-4, %rdx               # rdx = nl4 = nl & ~3 (vector bound)
    movq    %r13, %r10              # r10 = DRow = D
    movq    %r8, %r11               # r11 = tmpRow = tmp
    xorl    %ebp, %ebp              # i = 0

.Lp2_outer:
    cmpq    %rdi, %rbp
    jge     .Ldone

    # (a) scale D row i by beta
    xorl    %r9d, %r9d              # j = 0
.Lp2_scale_vec:
    cmpq    %rdx, %r9
    jge     .Lp2_scale_scalar
    vmulpd  (%r10,%r9,8), %ymm9, %ymm3
    vmovupd %ymm3, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %rcx, %r9
    jge     .Lp2_scale_done
    vmovsd  (%r10,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r9,8)
    addq    $1, %r9
    jmp     .Lp2_scale_scalar
.Lp2_scale_done:

    # (b) for k: D[i][:] += tmp[i][k] * C[k][:]
    movq    %r12, %rbx              # rbx = CRow = C
    xorl    %eax, %eax              # rax = k = 0
.Lp2_k:
    cmpq    %rsi, %rax
    jge     .Lp2_next
    vbroadcastsd (%r11,%rax,8), %ymm2   # ymm2 = tmp[i][k] in all 4 lanes
    xorl    %r9d, %r9d              # j = 0
.Lp2_j_vec:
    cmpq    %rdx, %r9
    jge     .Lp2_j_scalar
    vmulpd  (%rbx,%r9,8), %ymm2, %ymm3
    vaddpd  (%r10,%r9,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lp2_j_vec
.Lp2_j_scalar:
    cmpq    %rcx, %r9
    jge     .Lp2_j_done
    vmovsd  (%rbx,%r9,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r10,%r9,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r9,8)
    addq    $1, %r9
    jmp     .Lp2_j_scalar
.Lp2_j_done:
    addq    %r14, %rbx              # CRow += 8*nl (next row of C)
    addq    $1, %rax
    jmp     .Lp2_k

    # (c) advance to next i
.Lp2_next:
    addq    %r14, %r10              # DRow   += 8*nl
    addq    %r15, %r11              # tmpRow += 8*nj
    addq    $1, %rbp
    jmp     .Lp2_outer

    # ===============================================================
    # Epilogue
    # ===============================================================
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
