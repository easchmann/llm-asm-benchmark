# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
#                 tmp=r8, A=r9, B=8(%rsp), C=16(%rsp), D=24(%rsp) at entry.
#
# Computes:
#   tmp = alpha * A * B            (ni x nj, ni x nk * nk x nj)
#   D   = beta * D + tmp * C       (ni x nl, ni x nj * nj x nl)

    .text
    .globl mm2
    .p2align 4
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack now: [rsp+0]=saved rbx ... [rsp+40]=saved r15, [rsp+48]=retaddr,
    # [rsp+56]=B, [rsp+64]=C, [rsp+72]=D
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

# -------------------------------------------------------------------
# Phase 1: tmp = alpha * A * B
#   rbx = i, r13 = &tmp[i*nj], r14 = &A[i*nk], rbp = k,
#   r15 = &B[k*nj], rax = j, r9 = nj & -4
#   rsi (nj), rdx (nk), rdi (ni), xmm0 (alpha) unchanged.
# -------------------------------------------------------------------
    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # tmp row base
    movq    %r9, %r14               # A row base
    movq    %rsi, %r9
    andq    $-4, %r9                # nj4 = nj & ~3

.L1_row:
    # zero row i of tmp
    vpxor   %xmm4, %xmm4, %xmm4
    xorl    %eax, %eax
.L1_zv:
    cmpq    %r9, %rax               # j < nj4 ?
    jae     .L1_zt
    vmovups %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_zv
.L1_zt:
    movq    %r9, %rax
.L1_zs:
    cmpq    %rsi, %rax              # j < nj ?
    jae     .L1_zdone
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_zs
.L1_zdone:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # B row base
.L1_k:
    cmpq    %rdx, %rbp              # k < nk ?
    jae     .L1_kdone
    movsd   (%r14,%rbp,8), %xmm5    # A[i][k]
    vmulsd  %xmm0, %xmm5, %xmm5     # s = alpha * A[i][k]
    vbroadcastsd %xmm5, %ymm5       # broadcast s (AVX2 reg form)
    xorl    %eax, %eax
.L1_jv:
    cmpq    %r9, %rax               # j < nj4 ?
    jae     .L1_jt
    vmovups (%r13,%rax,8), %ymm4
    vmovups (%r15,%rax,8), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2     # s * B[k][j..j+3]
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_jv
.L1_jt:
    movq    %r9, %rax
.L1_js:
    cmpq    %rsi, %rax              # j < nj ?
    jae     .L1_jdone
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_js
.L1_jdone:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # next B row (+8*nj)
    jmp     .L1_k
.L1_kdone:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next tmp row (+8*nj)
    leaq    (%r14,%rdx,8), %r14     # next A row (+8*nk)
    cmpq    %rdi, %rbx              # i < ni ?
    jb      .L1_row

# -------------------------------------------------------------------
# Phase 2: D = beta * D + tmp * C
#   rbx = i, r13 = &tmp[i*nj], r14 = &D[i*nl], rbp = j,
#   r15 = &C[j*nl], rax = l, r9 = nl & -4, ymm3 = beta broadcast
#   rsi (nj), rcx (nl), rdi (ni), xmm1 (beta) unchanged.
# -------------------------------------------------------------------
    movq    %rcx, %r9
    andq    $-4, %r9                # nl4 = nl & ~3
    vbroadcastsd %xmm1, %ymm3       # beta broadcast
    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # tmp row base
    movq    %r12, %r14              # D row base

.L2_row:
    # scale row i of D by beta
    xorl    %eax, %eax
.L2_sv:
    cmpq    %r9, %rax               # l < nl4 ?
    jae     .L2_st
    vmovups (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2_sv
.L2_st:
    movq    %r9, %rax
.L2_ss:
    cmpq    %rcx, %rax              # l < nl ?
    jae     .L2_sdone
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .L2_ss
.L2_sdone:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # C row base
.L2_j:
    cmpq    %rsi, %rbp              # j < nj ?
    jae     .L2_jdone
    vbroadcastsd (%r13,%rbp,8), %ymm2   # tmp[i][j]
    xorl    %eax, %eax
.L2_lv:
    cmpq    %r9, %rax               # l < nl4 ?
    jae     .L2_lt
    vmovups (%r15,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5     # tmp[i][j] * C[j][l..l+3]
    vmovups (%r14,%rax,8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2_lv
.L2_lt:
    movq    %r9, %rax
.L2_ls:
    cmpq    %rcx, %rax              # l < nl ?
    jae     .L2_ldone
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r14,%rax,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .L2_ls
.L2_ldone:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # next C row (+8*nl)
    jmp     .L2_j
.L2_jdone:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next tmp row (+8*nj)
    leaq    (%r14,%rcx,8), %r14     # next D row (+8*nl)
    cmpq    %rdi, %rbx              # i < ni ?
    jb      .L2_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2
