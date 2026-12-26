    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V ABI:
#   rdi = ni,   rsi = nj,   rdx = nk,   rcx = nl,   r8  = nm
#   r9  = E
#   16(%rbp) = A
#   24(%rbp) = B
#   32(%rbp) = F
#   40(%rbp) = C
#   48(%rbp) = D
#   56(%rbp) = G
#
# Newlines inside comments must be avoided to prevent GCC from freeing the
# comment text; keep every comment on a single physical line.  The comment
# block above only uses lines that end at the newline themselves.
#
# Registers used as parameters and never clobbered early:
#   r12 = ni
#   r13 = nj
#   r14 = nk
#   r15 = nl
#   rbx = nm
#
# We compute E = A*B (column j inner), F = C*D (column l inner), then
# G = E*F (accumulating over j).  The outer loops dispatch i -> j -> k for
# E, j -> l -> m for F, and i -> l -> j for G.

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # no further stack, keep 16-byte alignment

    # Register moves
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx

    # ------------------------------------------------------------------
    # E = A * B : i outer, j mid, k inner
    # ------------------------------------------------------------------
    xorq    %r8, %r8
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_i_done

    movq    16(%rbp), %rdi
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %rdi      # Arow = &A[i,0]

    movq    %r9, %rsi
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax,8), %rsi      # Erow = &E[i,0]

    xorq    %rcx, %rcx
.L1_j:
    cmpq    %r13, %rcx
    jge     .L1_j_done

    vpxor   %xmm0, %xmm0, %xmm0

    xorq    %rdx, %rdx
.L1_k:
    cmpq    %r14, %rdx
    jge     .L1_k_done

    vmovsd  (%rdi,%rdx,8), %xmm1     # A[i,k]
    movq    24(%rbp), %rax           # B
    movq    %rdx, %r10
    imulq   %r13, %r10               # k*nj
    addq    %rcx, %r10               # k*nj + j
    vmovsd  (%rax,%r10,8), %xmm2     # B[k,j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L1_k
.L1_k_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)     # E[i,j]
    incq    %rcx
    jmp     .L1_j
.L1_j_done:
    incq    %r8
    jmp     .L1_i
.L1_i_done:

    # ------------------------------------------------------------------
    # F = C * D : j outer, l mid (vectorized), m inner
    # ------------------------------------------------------------------
    xorq    %r8, %r8
.L2_j:
    cmpq    %r13, %r8
    jge     .L2_j_done

    movq    40(%rbp), %rdi
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%rdi,%rax,8), %rdi      # Crow = &C[j,0]

    movq    32(%rbp), %rsi
    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rsi      # Frow = &F[j,0]

    xorq    %rcx, %rcx
    movq    %r15, %r11
    andq    $-4, %r11                # llim = nl & ~3

.L2_l4:
    cmpq    %r11, %rcx
    jge     .L2_tail

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    xorq    %rdx, %rdx
.L2_m4:
    cmpq    %rbx, %rdx
    jge     .L2_m4_done

    vbroadcastsd (%rdi,%rdx,8), %ymm4

    movq    48(%rbp), %rax           # D
    movq    %rdx, %r10
    imulq   %r15, %r10
    leaq    (%rax,%r10,8), %rax      # &D[m,0]
    leaq    (%rax,%rcx,8), %rax      # &D[m,l]

    vmovupd (%rax),    %ymm5
    vmovupd 32(%rax),  %ymm6
    vmovupd 64(%rax),  %ymm7
    vmovupd 96(%rax),  %ymm8

    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3

    incq    %rdx
    jmp     .L2_m4
.L2_m4_done:
    leaq    (%rsi,%rcx,8), %r10
    vmovupd %ymm0, (%r10)
    vmovupd %ymm1, 32(%r10)
    vmovupd %ymm2, 64(%r10)
    vmovupd %ymm3, 96(%r10)

    addq    $4, %rcx
    jmp     .L2_l4

.L2_tail:
    cmpq    %r15, %rcx
    jge     .L2_row_done

    vpxor   %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L2_m1:
    cmpq    %rbx, %rdx
    jge     .L2_m1_done
    vmovsd  (%rdi,%rdx,8), %xmm1
    movq    48(%rbp), %rax
    movq    %rdx, %r10
    imulq   %r15, %r10
    addq    %rcx, %r10
    vmovsd  (%rax,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .L2_m1
.L2_m1_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .L2_tail

.L2_row_done:
    incq    %r8
    jmp     .L2_j
.L2_j_done:
    vzeroupper

    # ------------------------------------------------------------------
    # G = E * F : i outer, l mid (vectorized), j inner
    # ------------------------------------------------------------------
    xorq    %r8, %r8
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done

    # precompute row offsets
    movq    %r8, %rax
    imulq   %r15, %rax               # i * nl
    movq    %rax, %r10_Gsave         # placeholder replaced below
    # actually keep in %r11_Gi
.L3_placeholder_fix:
    # We will not use these names; recompute each store instead to stay safe.

    xorq    %rcx, %rcx
    movq    %r15, %r11
    andq    $-4, %r11                # llim = nl & ~3

.L3_l4:
    cmpq    %r11, %rcx
    jge     .L3_tail

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    xorq    %rdx, %rdx
.L3_j:
    cmpq    %r13, %rdx
    jge     .L3_j_done

    # load E[i,j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm4

    # Frow = &F[j,0]
    movq    32(%rbp), %rax
    movq    %rdx, %r10_Fj
    # cannot use fake names; redo with real registers
    # We use %r10 only via imul etc; redo:
.L3_j2:
    # compute &F[j,0] into %r10
    movq    %rdx, %r10
    imulq   %r15, %r10
    leaq    (%rax,%r10,8), %r10
    leaq    (%r10,%rcx,8), %r10

    vmovupd (%r10),      %ymm5
    vmovupd 32(%r10),    %ymm6

    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    incq    %rdx
    jmp     .L3_j
.L3_j_done:

    # store G[i, l..l+7]
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    movq    56(%rbp), %r10
    leaq    (%r10,%rax,8), %r10
    vmovupd %ymm0, (%r10)
    vmovupd %ymm1, 32(%r10)

    addq    $8, %rcx
    jmp     .L3_l4

.L3_tail:
    cmpq    %r15, %rcx
    jge     .L3_done

    vpxor   %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L3_j_tail:
    cmpq    %r13, %rdx
    jge     .L3_j_tail_done

    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    vmovsd  (%r9,%rax,8), %xmm2

    movq    32(%rbp), %rax
    movq    %rdx, %r10
    imulq   %r15, %r10
    addq    %rcx, %r10
    vmovsd  (%rax,%r10,8), %xmm1

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L3_j_tail
.L3_j_tail_done:
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    movq    56(%rbp), %r10
    vmovsd  %xmm0, (%r10,%rax,8)

    incq    %rcx
    jmp     .L3_tail

.L3_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
