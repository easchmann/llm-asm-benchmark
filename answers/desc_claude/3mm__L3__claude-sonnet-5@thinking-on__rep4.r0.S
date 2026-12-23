# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Computes E = A*B (ni x nj), F = C*D (nj x nl), G = E*F (ni x nl)

    .text
    .globl mm3
    .type mm3,@function
mm3:
    push    %rbp
    mov     %rsp, %rbp
    sub     $96, %rsp

    # Save register arguments
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    movq    %r9,  -48(%rbp)    # E

    # Save stack arguments (A, B, F, C, D, G)
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)    # A
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)    # B
    movq    32(%rbp), %rax
    movq    %rax, -72(%rbp)    # F
    movq    40(%rbp), %rax
    movq    %rax, -80(%rbp)    # C
    movq    48(%rbp), %rax
    movq    %rax, -88(%rbp)    # D
    movq    56(%rbp), %rax
    movq    %rax, -96(%rbp)    # G

    # ----------------------------------------------------------------
    # Block 1: E = A * B
    #   rows = ni, inner = nk, cols = nj
    #   P = A (-56), Q = B (-64), OUT = E (-48)
    # ----------------------------------------------------------------
    xor     %r10, %r10            # i = 0
.L1_i:
    cmp     -8(%rbp), %r10        # i < ni
    jge     .L1_i_end
    xor     %r11, %r11            # j = 0
.L1_j:
    cmp     -16(%rbp), %r11       # j < nj
    jge     .L1_j_end
    pxor    %xmm0, %xmm0          # sum = 0
    xor     %r8, %r8              # k = 0
.L1_k:
    cmp     -24(%rbp), %r8        # k < nk
    jge     .L1_k_end

    movq    -56(%rbp), %r9        # A
    movq    %r10, %rax
    imulq   -24(%rbp), %rax       # i*nk
    addq    %r8, %rax             # i*nk + k
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    movq    -64(%rbp), %r9        # B
    movq    %r8, %rax
    imulq   -16(%rbp), %rax       # k*nj
    addq    %r11, %rax            # k*nj + j
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .L1_k
.L1_k_end:
    movq    -48(%rbp), %r9        # E
    movq    %r10, %rax
    imulq   -16(%rbp), %rax       # i*nj
    addq    %r11, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   %xmm0, (%rcx)

    incq    %r11
    jmp     .L1_j
.L1_j_end:
    incq    %r10
    jmp     .L1_i
.L1_i_end:

    # ----------------------------------------------------------------
    # Block 2: F = C * D
    #   rows = nj, inner = nm, cols = nl
    #   P = C (-80), Q = D (-88), OUT = F (-72)
    # ----------------------------------------------------------------
    xor     %r10, %r10            # i = 0
.L2_i:
    cmp     -16(%rbp), %r10       # i < nj
    jge     .L2_i_end
    xor     %r11, %r11            # j = 0
.L2_j:
    cmp     -32(%rbp), %r11       # j < nl
    jge     .L2_j_end
    pxor    %xmm0, %xmm0
    xor     %r8, %r8              # k = 0
.L2_k:
    cmp     -40(%rbp), %r8        # k < nm
    jge     .L2_k_end

    movq    -80(%rbp), %r9        # C
    movq    %r10, %rax
    imulq   -40(%rbp), %rax       # i*nm
    addq    %r8, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    movq    -88(%rbp), %r9        # D
    movq    %r8, %rax
    imulq   -32(%rbp), %rax       # k*nl
    addq    %r11, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .L2_k
.L2_k_end:
    movq    -72(%rbp), %r9        # F
    movq    %r10, %rax
    imulq   -32(%rbp), %rax       # i*nl
    addq    %r11, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   %xmm0, (%rcx)

    incq    %r11
    jmp     .L2_j
.L2_j_end:
    incq    %r10
    jmp     .L2_i
.L2_i_end:

    # ----------------------------------------------------------------
    # Block 3: G = E * F
    #   rows = ni, inner = nj, cols = nl
    #   P = E (-48), Q = F (-72), OUT = G (-96)
    # ----------------------------------------------------------------
    xor     %r10, %r10            # i = 0
.L3_i:
    cmp     -8(%rbp), %r10        # i < ni
    jge     .L3_i_end
    xor     %r11, %r11            # j = 0
.L3_j:
    cmp     -32(%rbp), %r11       # j < nl
    jge     .L3_j_end
    pxor    %xmm0, %xmm0
    xor     %r8, %r8              # k = 0
.L3_k:
    cmp     -16(%rbp), %r8        # k < nj
    jge     .L3_k_end

    movq    -48(%rbp), %r9        # E
    movq    %r10, %rax
    imulq   -16(%rbp), %rax       # i*nj
    addq    %r8, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm1

    movq    -72(%rbp), %r9        # F
    movq    %r8, %rax
    imulq   -32(%rbp), %rax       # k*nl
    addq    %r11, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .L3_k
.L3_k_end:
    movq    -96(%rbp), %r9        # G
    movq    %r10, %rax
    imulq   -32(%rbp), %rax       # i*nl
    addq    %r11, %rax
    leaq    (%r9, %rax, 8), %rcx
    movsd   %xmm0, (%rcx)

    incq    %r11
    jmp     .L3_j
.L3_j_end:
    incq    %r10
    jmp     .L3_i
.L3_i_end:

    leave
    ret

    .size mm3, .-mm3
