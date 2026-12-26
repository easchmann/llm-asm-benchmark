    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V ABI:
#   rdi = ni,       rsi = nj,      rdx = nk,   rcx = nl,  r8  = nm
#   r9  = E
#   16(%rbp) = A
#   24(%rbp) = B
#   32(%rbp) = F
#   40(%rbp) = C
#   48(%rbp) = D
#   56(%rbp) = G
#
# Strategy: compute E = A*B (ji-inner), F = C*D (l-inner, vectorized),
# then G = E*F accumulating over j with 4x unrolled l / 2x unrolled i.

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12            # r12 = ni
    movq    %rsi, %r13            # r13 = nj
    movq    %rdx, %r14            # r14 = nk
    movq    %rcx, %r15            # r15 = nl
    movq    %r8,  %rbx            # rbx = nm

    # ------------------------------------------------------------------
    # E = A * B   (ni x nk) (nk x nj) -> (ni x nj)
    # Loop order i -> j -> k (j inner, good locality on B)
    # ------------------------------------------------------------------
    xorq    %r8, %r8              # i = 0
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_i_done

    movq    16(%rbp), %rdi        # A
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %rdi   # Arow = &A[i,0]

    movq    %r9, %rsi             # E
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rsi,%rax,8), %rsi   # Erow = &E[i,0]

    xorq    %rcx, %rcx            # j = 0
.L1_j:
    cmpq    %r13, %rcx
    jge     .L1_j_done

    vzeroupper
    vxorpd  %xmm0, %xmm0, %xmm0   # sum = 0

    xorq    %rdx, %rdx            # k = 0
.L1_k:
    cmpq    %r14, %rdx
    jge     .L1_k_done

    movsd   (%rdi,%rdx,8), %xmm1          # A[i,k]
    movq    24(%rbp), %rax        # B
    movq    %rdx, %rsi_save
    movq    %rdx, %r10
    imulq   %r13, %r10            # k*nj
    addq    %rcx, %r10            # k*nj+j
    movsd   (%rax,%r10,8), %xmm2          # B[k,j]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rdx
    jmp     .L1_k
.L1_k_done:
    movsd   %xmm0, (%rsi,%rcx,8)          # E[i,j]
    incq    %rcx
    jmp     .L1_j
.L1_j_done:
    incq    %r8
    jmp     .L1_i
.L1_i_done:

    # ------------------------------------------------------------------
    # F = C * D  (nj x nm)(nm x nl) -> (nj x nl)
    # l inner, vectorized by 4
    # ------------------------------------------------------------------
    xorq    %r8, %r8              # j = 0
.L2_j:
    cmpq    %r13, %r8
    jge     .L2_j_done

    movq    40(%rbp), %rdi        # C
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%rdi,%rax,8), %rdi   # Crow = &C[j,0]

    movq    32(%rbp), %rsi        # F
    movq    %r8, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax,8), %rsi   # Frow = &F[j,0]

    xorq    %rcx, %rcx            # l = 0
    movq    %r15, %r11
    andq    $-4, %r11             # llim = nl & ~3

.L2_l4:
    cmpq    %r11, %rcx
    jge     .L2_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rdx, %rdx            # m = 0
.L2_m4:
    cmpq    %rbx, %rdx
    jge     .L2_m4_done

    vbroadcastsd (%rdi,%rdx,8), %ymm4     # C[j,m] x4

    movq    48(%rbp), %rax        # D
    movq    %rdx, %r10
    imulq   %r15, %r10
    leaq    (%rax,%r10,8), %rax   # &D[m,0]
    leaq    (%rax,%rcx,8), %rax   # &D[m,l]

    vmovupd (%rax),    %ymm5
    vmovupd 32(%rax),  %ymm6
    vmovupd 64(%rax),  %ymm7
    vmovupd 96(%rax),  %ymm8

    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm4, %ymm8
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

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L2_m1:
    cmpq    %rbx, %rdx
    jge     .L2_m1_done
    movsd   (%rdi,%rdx,8), %xmm1
    movq    48(%rbp), %rax
    movq    %rdx, %r10
    imulq   %r15, %r10
    addq    %rcx, %r10
    movsd   (%rax,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rdx
    jmp     .L2_m1
.L2_m1_done:
    movsd   %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .L2_tail

.L2_row_done:
    incq    %r8
    jmp     .L2_j
.L2_j_done:
    vzeroupper

    # ------------------------------------------------------------------
    # G = E * F  (ni x nj)(nj x nl) -> (ni x nl)
    # Two i's unrolled for latency; four l's unrolled for throughput.
    # ------------------------------------------------------------------
    xorq    %r8, %r8              # i = 0
.L3_i:
    movq    %r8, %rax
    addq    $1, %rax
    cmpq    %r12, %rax
    jg      .L3_last              # fewer than 2 rows left

    # Two rows: process i and i+1 together on every column chunk
    xorq    %rcx, %rcx            # l = 0
    movq    %r15, %r11
    andq    $-4, %r11

.L3_l4:
    cmpq    %r11, %rcx
    jge     .L3_l4_done

    # zero accumulators for two rows x four columns
    vxorpd  %ymm0, %ymm0, %ymm0   # i  , cols 0..3
    vxorpd  %ymm1, %ymm1, %ymm1   # i  , cols 4..7
    vxorpd  %ymm2, %ymm2, %ymm2   # i+1, cols 0..3
    vxorpd  %ymm3, %ymm3, %ymm3   # i+1, cols 4..7

    xorq    %rdx, %rdx            # j = 0
.L3_j4:
    cmpq    %r13, %rdx
    jge     .L3_j4_done

    # E[i,j]
    movq    %r8, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm4

    # E[i+1,j]
    movq    %r8, %rdi
    incq    %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm5

    # F[j,l] row base
    movq    32(%rbp), %rax        # F
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    leaq    (%rax,%rdi,8), %rdi
    leaq    (%rdi,%rcx,8), %rdi

    vmovupd (%rdi),      %ymm6
    vmovupd 32(%rdi),    %ymm7

    vperm2f128 $0x20, %ymm6, %ymm6, %ymm8   # low half x2
    vperm2f128 $0x20, %ymm7, %ymm7, %ymm9

    vbroadcastsd %xmm4, %ymm10
    vbroadcastsd %xmm5, %ymm11

    vmulpd  %ymm6, %ymm10, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm10, %ymm12
    vaddpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm11, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm11, %ymm12
    vaddpd  %ymm12, %ymm3, %ymm3

    incq    %rdx
    jmp     .L3_j4
.L3_j4_done:

    # store two rows x four columns
    movq    %r8, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    leaq    (%r10_G_placeholder)
    nop
    movq    56(%rbp), %rax        # G
    leaq    (%rax,%rdi,8), %rdi
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)

    movq    %r8, %rdi
    incq    %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movq    56(%rbp), %rax
    leaq    (%rax,%rdi,8), %rdi
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm3, 32(%rdi)

    addq    $4, %rcx
    jmp     .L3_l4
.L3_l4_done:

    # remaining columns for two rows
    cmpq    %r15, %rcx
    jge     .L3_two_done

.L3_l1:
    cmpq    %r15, %rcx
    jge     .L3_two_done

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    xorq    %rdx, %rdx
.L3_j1:
    cmpq    %r13, %rdx
    jge     .L3_j1_done
    movq    %r8, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm4
    movq    %r8, %rdi
    incq    %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm5
    movq    32(%rbp), %rax
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movsd   (%rax,%rdi,8), %xmm6
    vmulsd  %xmm6, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    incq    %rdx
    jmp     .L3_j1
.L3_j1_done:
    movq    %r8, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movq    56(%rbp), %rax
    movsd   %xmm0, (%rax,%rdi,8)
    movq    %r8, %rdi
    incq    %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movq    56(%rbp), %rax
    movsd   %xmm1, (%rax,%rdi,8)

    incq    %rcx
    jmp     .L3_l1

.L3_two_done:
    addq    $2, %r8
    jmp     .L3_i

.L3_last:
    cmpq    %r12, %r8
    jge     .L3_done

    # Single last row
    xorq    %rcx, %rcx
    movq    %r15, %r11
    andq    $-4, %r11
.L3_s_l4:
    cmpq    %r11, %rcx
    jge     .L3_s_tail

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rdx, %rdx
.L3_s_j4:
    cmpq    %r13, %rdx
    jge     .L3_s_j4_done
    movq    %r8, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm6
    movq    32(%rbp), %rax
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    leaq    (%rax,%rdi,8), %rdi
    leaq    (%rdi,%rcx,8), %rdi
    vmovupd (%rdi),   %ymm7
    vmovupd 32(%rdi), %ymm8
    vmulpd  %ymm7, %ymm6, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm6, %ymm9
    vaddpd  %ymm9, %ymm1, %ymm1
    incq    %rdx
    jmp     .L3_s_j4
.L3_s_j4_done:
    movq    %r8, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movq    56(%rbp), %rax
    leaq    (%rax,%rdi,8), %rdi
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    $4, %rcx
    jmp     .L3_s_l4

.L3_s_tail:
    cmpq    %r15, %rcx
    jge     .L3_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdx, %rdx
.L3_s_j1:
    cmpq    %r13, %rdx
    jge     .L3_s_j1_done
    movq    %r8, %rdi
    imulq   %r13, %rdi
    addq    %rdx, %rdi
    movsd   (%r9,%rdi,8), %xmm4
    movq    32(%rbp), %rax
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movsd   (%rax,%rdi,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    incq    %rdx
    jmp     .L3_s_j1
.L3_s_j1_done:
    movq    %r8, %rdi
    imulq   %r15, %rdi
    addq    %rcx, %rdi
    movq    56(%rbp), %rax
    movsd   %xmm0, (%rax,%rdi,8)
    incq    %rcx
    jmp     .L3_s_tail

.L3_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm3, .-mm3
