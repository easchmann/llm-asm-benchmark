# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B) * (C*D), using E = A*B (ni x nj) and
# F = C*D (nj x nl) as intermediate buffers.
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX/AVX2 (no AVX-512, no FMA3).

    .text
    .globl  mm3
    .type   mm3, @function
    .p2align 4

# -------------------------------------------------------------------------
# MATMUL rm, rs, rt, xm, ym, om, lb
#
#   Computes *om = (*xm) * (*ym) for row-major matrices:
#     *xm : rm x rs   (X)
#     *ym : rs x rt   (Y)
#     *om : rm x rt   (Out)   -- contents initially undefined
#
#   rm/rs/rt/xm/ym/om are memory operands holding the sizes/pointers.
#   lb is a label prefix to keep generated labels unique.
#
#   Algorithm: for every row i of the result,
#     - process columns in 8-wide blocks (two ymm accumulators), then
#     - 4-wide blocks (one ymm accumulator), then
#     - remaining 1..3 columns scalar,
#   each block accumulating over the full inner dimension S without
#   touching memory, then storing once.
# -------------------------------------------------------------------------
.macro MATMUL rm, rs, rt, xm, ym, om, lb

    mov    \rm, %r15                # R  = number of rows
    mov    \rs, %r14                # S  = inner dimension
    mov    \rt, %r13                # T  = number of columns
    mov    \xm, %r12                # XP = X
    mov    \ym, %r11                # YP = Y
    mov    \om, %r10                # OP = Out

    # ---- zero the whole output matrix (R*T doubles) ----
    vxorps %ymm3, %ymm3, %ymm3
    mov    %r15, %rax
    imul   %r13, %rax               # R*T doubles
    mov    %r10, %rdx               # running pointer
    mov    %rax, %rcx
    shr    $2, %rcx                 # 4-double chunks
    je     .Lz\lb\()t
.Lz\lb\()v:
    vmovupd %ymm3, (%rdx)
    add    $32, %rdx
    sub    $1, %rcx
    jne    .Lz\lb\()v
.Lz\lb\()t:
    and    $3, %rax
    je     .Lz\lb\()d
.Lz\lb\()s:
    movq   $0, (%rdx)
    add    $8, %rdx
    sub    $1, %rax
    jne    .Lz\lb\()s
.Lz\lb\()d:

    mov    %r13, %r8                # row stride of Y and Out, in bytes
    shl    $3, %r8
    mov    %r13, %rcx
    and    $-8, %rcx                # t8 = T & ~7
    mov    %r13, %rbx
    and    $-4, %rbx                # t4 = T & ~3
    xor    %edi, %edi               # i = 0

.Lrow\lb:
    mov    %rdi, %r9
    imul   %r13, %r9
    lea    (%r10,%r9,8), %r9        # Out row pointer

    # ---- 8-wide vector columns: j in [0, t8) ----
    xor    %edx, %edx               # jb = 0
.Lv8\lb:
    vxorps %ymm3, %ymm3, %ymm3      # acc0 = 0 (cols jb+0..jb+3)
    vxorps %ymm4, %ymm4, %ymm4      # acc1 = 0 (cols jb+4..jb+7)
    mov    %rdi, %rax
    imul   %r14, %rax
    lea    (%r12,%rax,8), %rax      # xp = &X[i*S]
    mov    %r11, %rbp               # yp = &Y[0][jb]... base Y
    xor    %esi, %esi               # kk = 0
.Lk8\lb:
    vbroadcastsd (%rax), %ymm0      # a = X[i][kk]
    vmovupd (%rbp), %ymm1
    vmovupd 32(%rbp), %ymm2
    vmulpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    vmulpd %ymm2, %ymm0, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    add    $8, %rax
    add    %r8, %rbp                # next row of Y
    add    $1, %rsi
    cmp    %r14, %rsi
    jb     .Lk8\lb
    vmovupd %ymm3, (%r9,%rdx,8)
    vmovupd %ymm4, 32(%r9,%rdx,8)
    add    $8, %rdx
    cmp    %rcx, %rdx
    jb     .Lv8\lb

    # ---- 4-wide vector columns: j in [t8, t4) ----
    cmp    %rbx, %rcx
    jae    .Lsc\lb
.Lv4\lb:
    vxorps %ymm3, %ymm3, %ymm3
    mov    %rdi, %rax
    imul   %r14, %rax
    lea    (%r12,%rax,8), %rax
    mov    %r11, %rbp
    xor    %esi, %esi
.Lk4\lb:
    vbroadcastsd (%rax), %ymm0
    vmovupd (%rbp), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    add    $8, %rax
    add    %r8, %rbp
    add    $1, %rsi
    cmp    %r14, %rsi
    jb     .Lk4\lb
    vmovupd %ymm3, (%r9,%rdx,8)
    add    $4, %rdx
    cmp    %rbx, %rdx
    jb     .Lv4\lb

    # ---- scalar tail columns: j in [t4, T) ----
.Lsc\lb:
    cmp    %r13, %rbx
    jae    .Ler\lb
.Lsv\lb:
    vxorps %xmm3, %xmm3, %xmm3      # scalar accumulator
    mov    %rdi, %rax
    imul   %r14, %rax
    lea    (%r12,%rax,8), %rax      # xp = &X[i*S]
    mov    %r11, %rbp               # yp = Y
    xor    %esi, %esi
.Lks\lb:
    vmovsd (%rax), %xmm0            # X[i][kk]
    vmulsd (%rbp,%rdx,8), %xmm0, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    add    $8, %rax
    add    %r8, %rbp                # next row of Y
    add    $1, %rsi
    cmp    %r14, %rsi
    jb     .Lks\lb
    vmovsd %xmm3, (%r9,%rdx,8)
    add    $1, %rdx
    cmp    %r13, %rdx
    jb     .Lsv\lb
.Ler\lb:
    add    $1, %rdi
    cmp    %r15, %rdi
    jb     .Lrow\lb
.endm

# -------------------------------------------------------------------------
# mm3
#
# Register args:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
# Stack args:     A, B, F, C, D, G
# -------------------------------------------------------------------------
mm3:
    sub    $104, %rsp
    mov    %rdi, (%rsp)             # ni
    mov    %rsi, 8(%rsp)            # nj
    mov    %rdx, 16(%rsp)           # nk
    mov    %rcx, 24(%rsp)           # nl
    mov    %r8, 32(%rsp)            # nm
    mov    %r9, 40(%rsp)            # E
    # caller stack frame (original rsp0 = rsp+104):
    #   A at 112(%rsp), B at 120(%rsp), F at 128(%rsp),
    #   C at 136(%rsp), D at 144(%rsp), G at 152(%rsp)

    # E(=r9 already saved) = A * B :  A is ni x nk, B is nk x nj, E is ni x nj
    MATMUL (%rsp),  16(%rsp),  8(%rsp), 112(%rsp), 120(%rsp),  40(%rsp), 1

    # F = C * D :  C is nj x nm, D is nm x nl, F is nj x nl
    MATMUL  8(%rsp), 32(%rsp), 24(%rsp), 136(%rsp), 144(%rsp), 128(%rsp), 2

    # G = E * F :  E is ni x nj, F is nj x nl, G is ni x nl
    MATMUL (%rsp),   8(%rsp), 24(%rsp),  40(%rsp), 128(%rsp), 152(%rsp), 3

    add    $104, %rsp
    ret
    .size  mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
