#
#  mm3 : chained triple matrix product
#
#        E (ni x nj) = A (ni x nk) * B (nk x nj)
#        F (nj x nl) = C (nj x nm) * D (nm x nl)
#        G (ni x nl) = E (ni x nj) * F (nj x nl)
#
#  GNU as, AT&T syntax, x86-64 Linux, System V ABI.
#  Uses only SSE2 / AVX / AVX2, no calls to anything else.
#
#  Matrix R (nr x nc) = X (nr x nd) * Y (nd x nc) is done by a helper that is
#  expanded as a macro (so the object file contains no CALL instructions):
#
#     for every block of 32 output columns:
#         for every output row:
#             8 ymm accumulators (32 columns) are accumulated over k in the
#             exact scalar order  acc = acc + X[i][k] * Y[k][j]  (no FMA, so
#             the results are bit identical with the reference C code).
#     remaining columns are handled with 4-wide blocks and, if needed, with a
#     scalar tail of at most 3 columns.
#

    .text

#----------------------------------------------------------------------
# GEMM id :  R (nr x nc) = X (nr x nd) * Y (nd x nc)      row-major
#   in registers:  rdi = nr, rsi = nc, rdx = nd, rcx = X, r8 = Y, r9 = R
#----------------------------------------------------------------------
.macro GEMM id
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    movq    %rdi,  0(%rsp)          # nr
    movq    %rsi,  8(%rsp)          # nc
    movq    %rdx, 16(%rsp)          # nd
    movq    %rcx, 24(%rsp)          # X
    movq    %r8,  32(%rsp)          # Y
    movq    %r9,  40(%rsp)          # R

    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 48(%rsp)          # scY = nc * 8   (row stride of Y and R)
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 56(%rsp)          # scX = nd * 8   (row stride of X)

    movq    %rsi, %rax
    shrq    $5, %rax
    movq    %rax, 64(%rsp)          # n32 = nc >> 5
    movq    %rsi, %rax
    andq    $31, %rax
    shrq    $2, %rax
    movq    %rax, 72(%rsp)          # n4  = (nc & 31) >> 2
    movq    %rsi, %rax
    andq    $3, %rax
    movq    %rax, 80(%rsp)          # ns  = nc & 3

    movq    48(%rsp), %r15          # r15 = scY
    movq    40(%rsp), %r13          # r13 = R column-block pointer
    movq    32(%rsp), %r14          # r14 = Y column-block pointer

    # ------------------ 32 columns at a time ------------------
    cmpq    $0, 64(%rsp)
    je     .L32e\id
    .p2align 4
.L32b\id:
    movq    24(%rsp), %rbx          # x row pointer
    movq    %r13, %r10              # R row pointer
    movq    0(%rsp), %rdi           # rows left
    .p2align 4
.L32r\id:
    vxorpd  %ymm4,  %ymm4,  %ymm4
    vxorpd  %ymm5,  %ymm5,  %ymm5
    vxorpd  %ymm6,  %ymm6,  %ymm6
    vxorpd  %ymm7,  %ymm7,  %ymm7
    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    movq    %rbx, %rax              # x walk over k
    movq    %r14, %rsi              # y walk over k
    movq    16(%rsp), %rdx          # k left
    .p2align 4
.L32k\id:
    vbroadcastsd      (%rax), %ymm3
    vmovupd   0(%rsi), %ymm12
    vmovupd  32(%rsi), %ymm13
    vmovupd  64(%rsi), %ymm14
    vmovupd  96(%rsi), %ymm15
    vmulpd  %ymm3, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm4,  %ymm4
    vmulpd  %ymm3, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm5,  %ymm5
    vmulpd  %ymm3, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm6,  %ymm6
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm7,  %ymm7
    vmovupd 128(%rsi), %ymm12
    vmovupd 160(%rsi), %ymm13
    vmovupd 192(%rsi), %ymm14
    vmovupd 224(%rsi), %ymm15
    vmulpd  %ymm3, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm8,  %ymm8
    vmulpd  %ymm3, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm9,  %ymm9
    vmulpd  %ymm3, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm11, %ymm11
    addq    $8, %rax
    addq    %r15, %rsi
    decq    %rdx
    jg     .L32k\id
    vmovupd %ymm4,   0(%r10)
    vmovupd %ymm5,  32(%r10)
    vmovupd %ymm6,  64(%r10)
    vmovupd %ymm7,  96(%r10)
    vmovupd %ymm8, 128(%r10)
    vmovupd %ymm9, 160(%r10)
    vmovupd %ymm10,192(%r10)
    vmovupd %ymm11,224(%r10)
    addq    %r15, %r10              # next row of R
    addq    56(%rsp), %rbx          # next row of X
    decq    %rdi
    jg     .L32r\id
    addq    $256, %r13              # next column block of R
    addq    $256, %r14              # next column block of Y
    decq    64(%rsp)
    jg     .L32b\id
.L32e\id:

    # ------------------ 4 columns at a time ------------------
    cmpq    $0, 72(%rsp)
    je     .L4e\id
    .p2align 4
.L4b\id:
    movq    24(%rsp), %rbx
    movq    %r13, %r10
    movq    0(%rsp), %rdi
    .p2align 4
.L4r\id:
    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %rbx, %rax
    movq    %r14, %rsi
    movq    16(%rsp), %rdx
    .p2align 4
.L4k\id:
    vbroadcastsd     (%rax), %ymm3
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $8, %rax
    addq    %r15, %rsi
    decq    %rdx
    jg     .L4k\id
    vmovupd %ymm4, 0(%r10)
    addq    %r15, %r10
    addq    56(%rsp), %rbx
    decq    %rdi
    jg     .L4r\id
    addq    $32, %r13
    addq    $32, %r14
    decq    72(%rsp)
    jg     .L4b\id
.L4e\id:

    # ------------- last 0..3 columns, scalar -------------
    cmpq    $0, 80(%rsp)
    je     .Lse\id
    movq    24(%rsp), %rbx          # x row pointer
    movq    %r13, %r10              # R row pointer
    movq    0(%rsp), %rdi           # rows left
.Lsr\id:
    movq    %r14, %r11              # y column pointer
    movq    %r10, %r12              # R column pointer
    movq    80(%rsp), %r9           # columns left
.Lsc\id:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rbx, %rax
    movq    %r11, %rsi
    movq    16(%rsp), %rdx
.Lsk\id:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r15, %rsi
    decq    %rdx
    jg     .Lsk\id
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    addq    $8, %r11
    decq    %r9
    jg     .Lsc\id
    addq    %r15, %r10
    addq    56(%rsp), %rbx
    decq    %rdi
    jg     .Lsr\id
.Lse\id:

    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.endm


#----------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#----------------------------------------------------------------------
    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    subq    $128, %rsp
    movq    %rdi,  0(%rsp)          # ni
    movq    %rsi,  8(%rsp)          # nj
    movq    %rdx, 16(%rsp)          # nk
    movq    %rcx, 24(%rsp)          # nl
    movq    %r8,  32(%rsp)          # nm
    movq    %r9,  40(%rsp)          # E

    # incoming stack arguments (offsets shifted by 128):
    #   A = 136(%rsp)   B = 144(%rsp)   F = 152(%rsp)
    #   C = 160(%rsp)   D = 168(%rsp)   G = 176(%rsp)

    # ---------------- E = A * B ----------------
    movq     0(%rsp), %rdi          # nr = ni
    movq     8(%rsp), %rsi          # nc = nj
    movq    16(%rsp), %rdx          # nd = nk
    movq    136(%rsp), %rcx         # X = A
    movq    144(%rsp), %r8          # Y = B
    movq    40(%rsp), %r9           # R = E
    GEMM     1

    # ---------------- F = C * D ----------------
    movq     8(%rsp), %rdi          # nr = nj
    movq    24(%rsp), %rsi          # nc = nl
    movq    32(%rsp), %rdx          # nd = nm
    movq    160(%rsp), %rcx         # X = C
    movq    168(%rsp), %r8          # Y = D
    movq    152(%rsp), %r9          # R = F
    GEMM     2

    # ---------------- G = E * F ----------------
    movq     0(%rsp), %rdi          # nr = ni
    movq    24(%rsp), %rsi          # nc = nl
    movq     8(%rsp), %rdx          # nd = nj
    movq    40(%rsp), %rcx          # X = E
    movq    152(%rsp), %r8          # Y = F
    movq    176(%rsp), %r9          # R = G
    GEMM     3

    vzeroupper
    addq    $128, %rsp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
