    .text

#=======================================================================
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
#   tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)          (ni x nj)
#   D(i,j)   = beta * D(i,j) + sum_k tmp(i,k)*C(k,j) (ni x nl)
#
# System V AMD64 argument locations:
#   rdi = ni      rsi = nj      rdx = nk      rcx = nl
#   xmm0 = alpha  xmm1 = beta
#   r8 = tmp      r9  = A
#   entry stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
#
# After the 6 pushes below: 56(%rsp) = B, 64(%rsp) = C, 72(%rsp) = D.
#
# Register use inside:
#   rdi/rsi/rdx/rcx : ni, nj, nk, nl (never modified)
#   r8  : tmp base
#   r10 : B base          r11 : C base
#   r12 : i               r13 : k
#   r14 : column counter j inside ROWOP
#   rbp : ROWOP main-loop end bound (scratch)
#   r9  : ROWOP remainder (scratch)
#   rbx : A row ptr (phase 1) / D row ptr (phase 2)
#   r15 : tmp row ptr
#   rax : B row ptr (phase 1) / C row ptr (phase 2)
#   ymm0/xmm0 : broadcast scalar A[i][k] or tmp[i][k]
#   ymm1/xmm1 : running value of the row being written
#   ymm2/xmm2 : loaded B / C row block
#   ymm13     : alpha x4
#   ymm14     : beta  x4
#=======================================================================

#-----------------------------------------------------------------------
# ROWOP: one row pass over L doubles.
#   \dst : base register of the row being written
#   \src : base register of the streaming row being read (kinds 0,1,3)
#   \len : register holding L (>= 1)
#   \kind: 0: dst[j]  = ymm0 * src[j]
#          1: dst[j] += ymm0 * src[j]
#          2: dst[j]  = ymm13 * dst[j]
#          3: dst[j]  = ymm14*dst[j] + ymm0*src[j]
#   \id  : unique label suffix
# Processes 4 elements/iter, then a 2-wide VEX-128 step if 2 remain,
# then a scalar step if 1 remains.  All accesses are unaligned.
#-----------------------------------------------------------------------
.macro ROWOP dst, src, len, kind, id
    xor    %r14, %r14                  # j = 0
    cmp    $4, \len
    jb     .Lrow_tail_\id              # L < 4: skip main loop
    mov    \len, %rbp
    sub    $3, %rbp                    # bound: run while j < L-3
    .p2align 4
.Lrow_v4_\id:
.if \kind == 0
    vmovupd (\src,%r14,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%r14,8)
.elseif \kind == 1
    vmovupd (\dst,%r14,8), %ymm1
    vmovupd (\src,%r14,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%r14,8)
.elseif \kind == 2
    vmovupd (\dst,%r14,8), %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%r14,8)
.elseif \kind == 3
    vmovupd (\dst,%r14,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd (\src,%r14,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%r14,8)
.endif
    add    $4, %r14
    cmp    %rbp, %r14
    jb     .Lrow_v4_\id
.Lrow_tail_\id:
    mov    \len, %r9
    sub    %r14, %r9                   # r9 = remaining elements (0..3)
    cmp    $2, %r9
    jb     .Lrow_chk1_\id
.if \kind == 0
    vmovupd (\src,%r14,8), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    vmovupd %xmm1, (\dst,%r14,8)
.elseif \kind == 1
    vmovupd (\dst,%r14,8), %xmm1
    vmovupd (\src,%r14,8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (\dst,%r14,8)
.elseif \kind == 2
    vmovupd (\dst,%r14,8), %xmm1
    vmulpd  %xmm13, %xmm1, %xmm1
    vmovupd %xmm1, (\dst,%r14,8)
.elseif \kind == 3
    vmovupd (\dst,%r14,8), %xmm1
    vmulpd  %xmm14, %xmm1, %xmm1
    vmovupd (\src,%r14,8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vmovupd %xmm1, (\dst,%r14,8)
.endif
    add    $2, %r14
.Lrow_chk1_\id:
    test   $1, %r9
    jz     .Lrow_done_\id
.if \kind == 0
    vmovsd  (\src,%r14,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%r14,8)
.elseif \kind == 1
    vmovsd  (\dst,%r14,8), %xmm1
    vmovsd  (\src,%r14,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%r14,8)
.elseif \kind == 2
    vmovsd  (\dst,%r14,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%r14,8)
.elseif \kind == 3
    vmovsd  (\dst,%r14,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  (\src,%r14,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%r14,8)
.endif
.Lrow_done_\id:
.endm

    .p2align 4
    .globl  mm2
    .type   mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    mov    56(%rsp), %r10              # r10 = B
    mov    64(%rsp), %r11              # r11 = C
    vbroadcastsd %xmm0, %ymm13         # ymm13 = alpha x4
    vbroadcastsd %xmm1, %ymm14         # ymm14 = beta  x4

# ---------------------------------------------------------------------
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# ---------------------------------------------------------------------
    mov    %r9, %rbx                   # rbx = current A row
    mov    %r8, %r15                   # r15 = current tmp row
    xor    %r12, %r12                  # i = 0
    .p2align 4
.Lp1_i:
    mov    %r10, %rax                  # rax = B row 0
    vbroadcastsd (%rbx), %ymm0         # A[i][0]
    ROWOP  %r15, %rax, %rsi, 0, p1k0   # tmp row = A[i][0] * B[0][:]
    mov    $1, %r13
    cmp    %rdx, %r13
    jae    .Lp1_alpha                  # nk == 1: nothing to accumulate
    .p2align 4
.Lp1_k:
    lea    (%rax,%rsi,8), %rax         # B row k
    vbroadcastsd (%rbx,%r13,8), %ymm0  # A[i][k]
    ROWOP  %r15, %rax, %rsi, 1, p1kk   # tmp row += A[i][k] * B[k][:]
    add    $1, %r13
    cmp    %rdx, %r13
    jb     .Lp1_k
.Lp1_alpha:
    ROWOP  %r15, %rax, %rsi, 2, p1al   # tmp row *= alpha
    lea    (%rbx,%rdx,8), %rbx         # next A row (stride nk)
    lea    (%r15,%rsi,8), %r15         # next tmp row (stride nj)
    add    $1, %r12
    cmp    %rdi, %r12
    jb     .Lp1_i

# ---------------------------------------------------------------------
# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# ---------------------------------------------------------------------
    mov    72(%rsp), %rbx              # rbx = D row 0
    mov    %r8, %r15                   # r15 = tmp row 0
    xor    %r12, %r12                  # i = 0
    .p2align 4
.Lp2_i:
    mov    %r11, %rax                  # rax = C row 0
    vbroadcastsd (%r15), %ymm0         # tmp[i][0]
    ROWOP  %rbx, %rax, %rcx, 3, p2k0   # D = beta*D + tmp[i][0]*C[0][:]
    mov    $1, %r13
    cmp    %rsi, %r13
    jae    .Lp2_next                   # nj == 1: nothing to accumulate
    .p2align 4
.Lp2_k:
    lea    (%rax,%rcx,8), %rax         # C row k
    vbroadcastsd (%r15,%r13,8), %ymm0  # tmp[i][k]
    ROWOP  %rbx, %rax, %rcx, 1, p2kk   # D row += tmp[i][k] * C[k][:]
    add    $1, %r13
    cmp    %rsi, %r13
    jb     .Lp2_k
.Lp2_next:
    lea    (%r15,%rsi,8), %r15         # next tmp row (stride nj)
    lea    (%rbx,%rcx,8), %rbx         # next D row (stride nl)
    add    $1, %r12
    cmp    %rdi, %r12
    jb     .Lp2_i

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size  mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
