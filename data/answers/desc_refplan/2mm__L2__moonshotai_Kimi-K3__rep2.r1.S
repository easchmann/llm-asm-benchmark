# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# D = alpha * A * B * C + beta * D        (tmp = alpha * A * B scratch)
#
# SysV args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#            r8=tmp, r9=A, B/C/D on the stack.
# After 6 pushes: B=56(%rsp), C=64(%rsp), D=72(%rsp).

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

    movq    56(%rsp), %r10          # r10 = B
    movq    64(%rsp), %r11          # r11 = C
    movq    72(%rsp), %r12          # r12 = D

# ----------------------------------------------------------------------
# Phase 1: tmp[i][:] = sum_k (alpha * A[i][k]) * B[k][:]
#   rbx = i, r13 = &tmp[i][0], r14 = &A[i][0]
#   rbp = k, r15 = &B[k][0], rax = j, r9 = nj & -4
# ----------------------------------------------------------------------
    movq    %r9, %r14               # r14 = &A[0][0]  (r9 reusable now)
    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj rounded down to multiple of 4
    vxorpd  %ymm6, %ymm6, %ymm6     # ymm6 = 0.0 (for clearing tmp rows)

    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # r13 = &tmp[0][0]
.Lp1_row:
    # ---- zero tmp[i][0 .. nj-1] ----
    xorl    %eax, %eax              # j = 0
.Lp1_zv:
    cmpq    %r9, %rax               # check before storing: safe when nj < 4
    jae     .Lp1_zvdone
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zv
.Lp1_zvdone:
.Lp1_zs:
    cmpq    %rsi, %rax
    jae     .Lp1_zdone
    vmovsd  %xmm6, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zs
.Lp1_zdone:

    # ---- for k in 0 .. nk-1: tmp[i][:] += (alpha*A[i][k]) * B[k][:] ----
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # r15 = &B[0][0]
.Lp1_k:
    vmovsd  (%r14,%rbp,8), %xmm2    # xmm2 = A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = s x4 (xmm2 stays = s)
    xorl    %eax, %eax              # j = 0
.Lp1_jv:
    cmpq    %r9, %rax
    jae     .Lp1_jvdone
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jv
.Lp1_jvdone:
.Lp1_js:
    cmpq    %rsi, %rax
    jae     .Lp1_kdone
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_js
.Lp1_kdone:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # r15 -> B row k+1
    cmpq    %rdx, %rbp
    jb      .Lp1_k

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # r13 -> tmp row i+1
    leaq    (%r14,%rdx,8), %r14     # r14 -> A row i+1
    cmpq    %rdi, %rbx
    jb      .Lp1_row

# ----------------------------------------------------------------------
# Phase 2: D[i][:] = beta * D[i][:] + sum_j tmp[i][j] * C[j][:]
#   rbx = i, r13 = &tmp[i][0], r14 = &D[i][0]
#   rbp = j, r15 = &C[j][0], rax = l, r9 = nl & -4
# ----------------------------------------------------------------------
    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl rounded down to multiple of 4
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta x4

    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # r13 = &tmp[0][0]
    movq    %r12, %r14              # r14 = &D[0][0]
.Lp2_row:
    # ---- D[i][:] *= beta ----
    xorl    %eax, %eax              # l = 0
.Lp2_sv:
    cmpq    %r9, %rax               # check before storing: safe when nl < 4
    jae     .Lp2_svdone
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_sv
.Lp2_svdone:
.Lp2_ss:
    cmpq    %rcx, %rax
    jae     .Lp2_sdone
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_ss
.Lp2_sdone:

    # ---- for j in 0 .. nj-1: D[i][:] += tmp[i][j] * C[j][:] ----
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # r15 = &C[0][0]
.Lp2_j:
    vbroadcastsd (%r13,%rbp,8), %ymm2   # ymm2 = tmp[i][j] x4 (xmm2 = value)
    xorl    %eax, %eax              # l = 0
.Lp2_lv:
    cmpq    %r9, %rax
    jae     .Lp2_lvdone
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_lv
.Lp2_lvdone:
.Lp2_ls:
    cmpq    %rcx, %rax
    jae     .Lp2_jdone
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_ls
.Lp2_jdone:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # r15 -> C row j+1
    cmpq    %rsi, %rbp
    jb      .Lp2_j

    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # r13 -> tmp row i+1
    leaq    (%r14,%rcx,8), %r14     # r14 -> D row i+1
    cmpq    %rdi, %rbx
    jb      .Lp2_row

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
