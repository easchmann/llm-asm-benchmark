    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Integer/pointer args (SysV AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D   (at entry, before our sub)
#
# Local frame layout (after "sub $88, %rsp"):
#   0(%rsp)  = ni
#   8(%rsp)  = nj
#   16(%rsp) = nk
#   24(%rsp) = nl
#   32(%rsp) = alpha
#   40(%rsp) = beta
#   48(%rsp) = tmp
#   56(%rsp) = A
#   64(%rsp) = B
#   72(%rsp) = C
#   80(%rsp) = D

mm2:
    subq    $88, %rsp

    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movsd   %xmm0, 32(%rsp)    # alpha
    movsd   %xmm1, 40(%rsp)    # beta
    movq    %r8, 48(%rsp)      # tmp
    movq    %r9, 56(%rsp)      # A

    movq    96(%rsp), %rax     # B (caller stack arg)
    movq    %rax, 64(%rsp)
    movq    104(%rsp), %rax    # C
    movq    %rax, 72(%rsp)
    movq    112(%rsp), %rax    # D
    movq    %rax, 80(%rsp)

    # ---------------------------------------------------------
    # Loop 1: tmp = alpha * A * B   (ni x nj)
    # ---------------------------------------------------------
    xorq    %r10, %r10          # i = 0
L1_i:
    cmpq    0(%rsp), %r10
    jge     L1_end

    xorq    %r11, %r11          # j = 0
L1_j:
    cmpq    8(%rsp), %r11
    jge     L1_j_end

    xorps   %xmm0, %xmm0        # acc = 0
    xorq    %r8, %r8            # k = 0
L1_k:
    cmpq    16(%rsp), %r8
    jge     L1_k_end

    # A[i*nk + k]
    movq    %r10, %rax
    imulq   16(%rsp), %rax
    addq    %r8, %rax
    movq    56(%rsp), %rcx
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax), %xmm1

    # B[k*nj + j]
    movq    %r8, %rdx
    imulq   8(%rsp), %rdx
    addq    %r11, %rdx
    movq    64(%rsp), %rcx
    leaq    (%rcx,%rdx,8), %rdx
    movsd   (%rdx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     L1_k
L1_k_end:

    movsd   32(%rsp), %xmm1     # alpha
    mulsd   %xmm1, %xmm0

    # tmp[i*nj + j] = acc
    movq    %r10, %rax
    imulq   8(%rsp), %rax
    addq    %r11, %rax
    movq    48(%rsp), %rcx
    leaq    (%rcx,%rax,8), %rax
    movsd   %xmm0, (%rax)

    incq    %r11
    jmp     L1_j
L1_j_end:
    incq    %r10
    jmp     L1_i
L1_end:

    # ---------------------------------------------------------
    # Loop 2: D = tmp * C + beta * D   (ni x nl)
    # ---------------------------------------------------------
    xorq    %r10, %r10          # i = 0
L2_i:
    cmpq    0(%rsp), %r10
    jge     L2_end

    xorq    %r11, %r11          # l = 0
L2_l:
    cmpq    24(%rsp), %r11
    jge     L2_l_end

    # address of D[i*nl + l]
    movq    %r10, %rax
    imulq   24(%rsp), %rax
    addq    %r11, %rax
    movq    80(%rsp), %rcx
    leaq    (%rcx,%rax,8), %r9

    movsd   (%r9), %xmm0
    movsd   40(%rsp), %xmm1     # beta
    mulsd   %xmm1, %xmm0        # acc = D * beta

    xorq    %r8, %r8            # j = 0
L2_j:
    cmpq    8(%rsp), %r8
    jge     L2_j_end

    # tmp[i*nj + j]
    movq    %r10, %rax
    imulq   8(%rsp), %rax
    addq    %r8, %rax
    movq    48(%rsp), %rcx
    leaq    (%rcx,%rax,8), %rax
    movsd   (%rax), %xmm1

    # C[j*nl + l]
    movq    %r8, %rdx
    imulq   24(%rsp), %rdx
    addq    %r11, %rdx
    movq    72(%rsp), %rcx
    leaq    (%rcx,%rdx,8), %rdx
    movsd   (%rdx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     L2_j
L2_j_end:
    movsd   %xmm0, (%r9)

    incq    %r11
    jmp     L2_l
L2_l_end:
    incq    %r10
    jmp     L2_i
L2_end:

    addq    $88, %rsp
    ret

    .size mm2, .-mm2
