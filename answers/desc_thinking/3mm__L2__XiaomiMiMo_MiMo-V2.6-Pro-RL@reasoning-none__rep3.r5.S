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
# Register assignments:
#   r12 = ni
#   r13 = nj
#   r14 = nk
#   r15 = nl
#   rbx = nm
#
# Method:
#   E = A*B computed as: for each i, dot product over k for each j
#   F = C*D computed as: for each j, vectorized over l, loop over m
#   G = E*F computed as: for each i, vectorized over l, loop over j

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register moves
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx

    # =================================================================
    # E = A * B  (i outer, j mid, k inner)
    # =================================================================
    xorq    %r8, %r8
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_i_done

    movq    16(%rbp), %rdi       # A
    movq    %r8, %rax
    imulq   %r14, %rax           # i*nk
    leaq    (%rdi,%rax,8), %rdi  # &A[i,0]

    movq    %r9, %rsi            # E
    movq    %r8, %rax
    imulq   %r13, %rax           # i*nj
    leaq    (%rsi,%rax,8), %rsi  # &E[i,0]

    # load B base once per i
    movq    24(%rbp), %r10       # B base

    xorq    %rcx, %rcx
.L1_j:
    cmpq    %r13, %rcx
    jge     .L1_j_done

    vxorpd  %xmm0, %xmm0, %xmm0

    xorq    %rdx, %rdx
.L1_k:
    cmpq    %r14, %rdx
    jge     .L1_k_done

    vmovsd  (%rdi,%rdx,8), %xmm1        # A[i,k]

    # B[k,j] at base + (k*nj + j)*8
    movq    %rdx, %rax
    imulq   %r13, %rax                  # k*nj
    addq    %rcx, %rax                  # + j
    vmovsd  (%r10,%rax,8), %xmm2        # B[k,j]

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L1_k
.L1_k_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)        # E[i,j]
    incq    %rcx
    jmp     .L1_j
.L1_j_done:
    incq    %r8
    jmp     .L1_i
.L1_i_done:

    # =================================================================
    # F = C * D  (j outer, l mid [vectorized], m inner)
    # =================================================================
    xorq    %r8, %r8
.L2_j:
    cmpq    %r13, %r8
    jge     .L2_j_done

    movq    40(%rbp), %rdi       # C
    movq    %r8, %rax
    imulq   %rbx, %rax           # j*nm
    leaq    (%rdi,%rax,8), %rdi  # &C[j,0]

    movq    32(%rbp), %rsi       # F
    movq    %r8, %rax
    imulq   %r15, %rax           # j*nl
    leaq    (%rsi,%rax,8), %rsi  # &F[j,0]

    # load D base once per j
    movq    48(%rbp), %r10       # D base

    xorq    %rcx, %rcx
    movq    %r15, %r11
    andq    $-4, %r11            # llim = nl & ~3

.L2_l4:
    cmpq    %r11, %rcx
    jge     .L2_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rdx, %rdx
.L2_m4:
    cmpq    %rbx, %rdx
    jge     .L2_m4_done

    vbroadcastsd (%rdi,%rdx,8), %ymm4   # C[j,m]

    # D[m,l] at base + (m*nl + l)*8
    movq    %rdx, %rax
    imulq   %r15, %rax                  # m*nl
    addq    %rcx, %rax                  # + l
    leaq    (%r10,%rax,8), %rax         # &D[m,l]

    vmovupd (%rax),    %ymm5            # 4 doubles
    vmovupd 32(%rax),  %ymm6            # next 4 doubles

    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    incq    %rdx
    jmp     .L2_m4
.L2_m4_done:
    leaq    (%rsi,%rcx,8), %r11
    vmovupd %ymm0, (%r11)
    vmovupd %ymm1, 32(%r11)

    addq    $8, %rcx                     # advance l by 8 (2 ymm regs)
    jmp     .L2_l4

.L2_tail:
    cmpq    %r15, %rcx
    jge     .L2_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L2_m1:
    cmpq    %rbx, %rdx
    jge     .L2_m1_done

    vmovsd  (%rdi,%rdx,8), %xmm1         # C[j,m]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    vmovsd  (%r10,%rax,8), %xmm2         # D[m,l]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .L2_m1
.L2_m1_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)         # F[j,l]
    incq    %rcx
    jmp     .L2_tail

.L2_row_done:
    incq    %r8
    jmp     .L2_j
.L2_j_done:
    vzeroupper

    # =================================================================
    # G = E * F  (i outer, l mid [vectorized], j inner)
    # =================================================================
    xorq    %r8, %r8
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done

    movq    %r8, %rax
    imulq   %r15, %rax           # i*nl
    movq    %rax, %rdi           # save G row offset in rdi

    # load F base once per i
    movq    32(%rbp), %rsi       # F base

    xorq    %rcx, %rcx
    movq    %r15, %r11
    andq    $-4, %r11            # llim = nl & ~3

.L3_l4:
    cmpq    %r11, %rcx
    jge     .L3_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rdx, %rdx
.L3_j:
    cmpq    %r13, %rdx
    jge     .L3_j_done

    # E[i,j] at E + (i*nj + j)*8
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    vmovsd  (%r9,%rax,8), %xmm2        # E[i,j]
    vbroadcastsd %xmm2, %ymm4

    # F[j,l] at F + (j*nl + l)*8
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%rsi,%rax,8), %rax        # &F[j,l]

    vmovupd (%rax),    %ymm5
    vmovupd 32(%rax),  %ymm6

    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    incq    %rdx
    jmp     .L3_j
.L3_j_done:

    # G[i,l] at G + (i*nl + l)*8
    movq    %rdi, %rax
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

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L3_j_tail:
    cmpq    %r13, %rdx
    jge     .L3_j_tail_done

    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    vmovsd  (%r9,%rax,8), %xmm2        # E[i,j]

    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    vmovsd  (%rsi,%rax,8), %xmm1       # F[j,l]

    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .L3_j_tail
.L3_j_tail_done:
    movq    %rdi, %rax
    addq    %rcx, %rax
    movq    56(%rbp), %r10
    vmovsd  %xmm0, (%r10,%rax,8)       # G[i,l]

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
