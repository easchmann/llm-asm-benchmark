    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
#   xmm0 = alpha, xmm1 = beta
#   stack: [rbp+16] = B, [rbp+24] = C, [rbp+32] = D   (after push %rbp; mov %rsp,%rbp)
#
# Local stack layout (relative to rbp):
#   -8   ni
#   -16  nj
#   -24  nk
#   -32  nl
#   -40  alpha
#   -48  beta
#   -56  tmp
#   -64  A
#   -72  B
#   -80  C
#   -88  D
#   -96  loop var i
#   -104 loop var j
#   -112 loop var (k or l)

mm2:
    push    %rbp
    mov     %rsp, %rbp
    sub     $128, %rsp

    mov     %rdi, -8(%rbp)
    mov     %rsi, -16(%rbp)
    mov     %rdx, -24(%rbp)
    mov     %rcx, -32(%rbp)
    movsd   %xmm0, -40(%rbp)
    movsd   %xmm1, -48(%rbp)
    mov     %r8, -56(%rbp)
    mov     %r9, -64(%rbp)

    mov     16(%rbp), %rax
    mov     %rax, -72(%rbp)
    mov     24(%rbp), %rax
    mov     %rax, -80(%rbp)
    mov     32(%rbp), %rax
    mov     %rax, -88(%rbp)

    # ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------
    movq    $0, -96(%rbp)          # i = 0
L1_i:
    mov     -96(%rbp), %rax
    cmp     -8(%rbp), %rax
    jge     L1_i_end

    movq    $0, -104(%rbp)         # j = 0
L1_j:
    mov     -104(%rbp), %rax
    cmp     -16(%rbp), %rax
    jge     L1_j_end

    xorpd   %xmm2, %xmm2           # sum = 0
    movq    $0, -112(%rbp)         # k = 0
L1_k:
    mov     -112(%rbp), %rax
    cmp     -24(%rbp), %rax
    jge     L1_k_end

    mov     -96(%rbp), %rax        # i
    imul    -24(%rbp), %rax        # i*nk
    add     -112(%rbp), %rax       # + k
    mov     -64(%rbp), %rdx        # A
    movsd   (%rdx,%rax,8), %xmm3   # A[i*nk+k]

    mov     -112(%rbp), %rax       # k
    imul    -16(%rbp), %rax        # k*nj
    add     -104(%rbp), %rax       # + j
    mov     -72(%rbp), %rdx        # B
    movsd   (%rdx,%rax,8), %xmm4   # B[k*nj+j]

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2           # sum += a*b

    incq    -112(%rbp)
    jmp     L1_k
L1_k_end:

    mulsd   -40(%rbp), %xmm2       # sum *= alpha

    mov     -96(%rbp), %rax
    imul    -16(%rbp), %rax        # i*nj
    add     -104(%rbp), %rax       # + j
    mov     -56(%rbp), %rdx        # tmp
    movsd   %xmm2, (%rdx,%rax,8)

    incq    -104(%rbp)
    jmp     L1_j
L1_j_end:

    incq    -96(%rbp)
    jmp     L1_i
L1_i_end:

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq    $0, -96(%rbp)          # i = 0
L2_i:
    mov     -96(%rbp), %rax
    cmp     -8(%rbp), %rax
    jge     L2_i_end

    # scale D row by beta
    movq    $0, -112(%rbp)         # l = 0
L2_scale_l:
    mov     -112(%rbp), %rax
    cmp     -32(%rbp), %rax
    jge     L2_scale_end

    mov     -96(%rbp), %rax
    imul    -32(%rbp), %rax        # i*nl
    add     -112(%rbp), %rax       # + l
    mov     -88(%rbp), %rdx        # D
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   -48(%rbp), %xmm2
    movsd   %xmm2, (%rdx,%rax,8)

    incq    -112(%rbp)
    jmp     L2_scale_l
L2_scale_end:

    movq    $0, -104(%rbp)         # j = 0
L2_j:
    mov     -104(%rbp), %rax
    cmp     -16(%rbp), %rax
    jge     L2_j_end

    mov     -96(%rbp), %rax
    imul    -16(%rbp), %rax        # i*nj
    add     -104(%rbp), %rax       # + j
    mov     -56(%rbp), %rdx        # tmp
    movsd   (%rdx,%rax,8), %xmm5   # t = tmp[i][j]

    movq    $0, -112(%rbp)         # l = 0
L2_l:
    mov     -112(%rbp), %rax
    cmp     -32(%rbp), %rax
    jge     L2_l_end

    mov     -104(%rbp), %rax       # j
    imul    -32(%rbp), %rax        # j*nl
    add     -112(%rbp), %rax       # + l
    mov     -80(%rbp), %rdx        # C
    movsd   (%rdx,%rax,8), %xmm6   # C[j][l]

    mulsd   %xmm5, %xmm6           # t * C[j][l]

    mov     -96(%rbp), %rax        # i
    imul    -32(%rbp), %rax        # i*nl
    add     -112(%rbp), %rax       # + l
    mov     -88(%rbp), %rdx        # D
    movsd   (%rdx,%rax,8), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rdx,%rax,8)

    incq    -112(%rbp)
    jmp     L2_l
L2_l_end:

    incq    -104(%rbp)
    jmp     L2_j
L2_j_end:

    incq    -96(%rbp)
    jmp     L2_i
L2_i_end:

    leave
    ret

    .size mm2, .-mm2
