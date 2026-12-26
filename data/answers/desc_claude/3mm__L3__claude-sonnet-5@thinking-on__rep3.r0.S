# mm3: compute G = (A*B) * (C*D)
#   A: ni x nk, B: nk x nj  -> E: ni x nj (scratch)
#   C: nj x nm, D: nm x nl  -> F: nj x nl (scratch)
#   E: ni x nj, F: nj x nl  -> G: ni x nl
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV AMD64 arg registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# Stack args (at entry, before our own prologue):
#   8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

.globl mm3
.text
mm3:
    movq    %rsp, %r10          # r10 = pointer to return address (original rsp)
    subq    $96, %rsp           # local frame for 12 qwords

    # save register args to local slots
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E

    # save stack args to local slots
    movq    8(%r10), %rax
    movq    %rax, 48(%rsp)      # A
    movq    16(%r10), %rax
    movq    %rax, 56(%rsp)      # B
    movq    24(%r10), %rax
    movq    %rax, 64(%rsp)      # F
    movq    32(%r10), %rax
    movq    %rax, 72(%rsp)      # C
    movq    40(%r10), %rax
    movq    %rax, 80(%rsp)      # D
    movq    48(%r10), %rax
    movq    %rax, 88(%rsp)      # G

    #############################################
    # Phase 1: E = A * B   (ni x nk)*(nk x nj) -> ni x nj
    #############################################
    xorq    %r10, %r10          # i = 0
.p1_i:
    movq    0(%rsp), %rax       # ni
    cmpq    %rax, %r10
    jge     .p1_i_end

    xorq    %r11, %r11          # j = 0
.p1_j:
    movq    8(%rsp), %rax       # nj
    cmpq    %rax, %r11
    jge     .p1_j_end

    xorpd   %xmm0, %xmm0        # sum = 0
    xorq    %rcx, %rcx          # k = 0
.p1_k:
    movq    16(%rsp), %rax      # nk
    cmpq    %rax, %rcx
    jge     .p1_k_end

    movq    %r10, %rax
    imulq   16(%rsp), %rax      # i*nk
    addq    %rcx, %rax          # i*nk+k
    movq    48(%rsp), %rdx      # A base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm1       # A[i,k]

    movq    %rcx, %rax
    imulq   8(%rsp), %rax       # k*nj
    addq    %r11, %rax          # k*nj+j
    movq    56(%rsp), %rdx      # B base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm2       # B[k,j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .p1_k
.p1_k_end:
    movq    %r10, %rax
    imulq   8(%rsp), %rax       # i*nj
    addq    %r11, %rax          # i*nj+j
    movq    40(%rsp), %rdx      # E base
    leaq    (%rdx,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %r11
    jmp     .p1_j
.p1_j_end:
    incq    %r10
    jmp     .p1_i
.p1_i_end:

    #############################################
    # Phase 2: F = C * D   (nj x nm)*(nm x nl) -> nj x nl
    #############################################
    xorq    %r10, %r10          # i = 0
.p2_i:
    movq    8(%rsp), %rax       # nj
    cmpq    %rax, %r10
    jge     .p2_i_end

    xorq    %r11, %r11          # j = 0
.p2_j:
    movq    24(%rsp), %rax      # nl
    cmpq    %rax, %r11
    jge     .p2_j_end

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.p2_k:
    movq    32(%rsp), %rax      # nm
    cmpq    %rax, %rcx
    jge     .p2_k_end

    movq    %r10, %rax
    imulq   32(%rsp), %rax      # i*nm
    addq    %rcx, %rax
    movq    72(%rsp), %rdx      # C base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm1       # C[i,k]

    movq    %rcx, %rax
    imulq   24(%rsp), %rax      # k*nl
    addq    %r11, %rax
    movq    80(%rsp), %rdx      # D base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm2       # D[k,j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .p2_k
.p2_k_end:
    movq    %r10, %rax
    imulq   24(%rsp), %rax      # i*nl
    addq    %r11, %rax
    movq    64(%rsp), %rdx      # F base
    leaq    (%rdx,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %r11
    jmp     .p2_j
.p2_j_end:
    incq    %r10
    jmp     .p2_i
.p2_i_end:

    #############################################
    # Phase 3: G = E * F   (ni x nj)*(nj x nl) -> ni x nl
    #############################################
    xorq    %r10, %r10          # i = 0
.p3_i:
    movq    0(%rsp), %rax       # ni
    cmpq    %rax, %r10
    jge     .p3_i_end

    xorq    %r11, %r11          # j = 0
.p3_j:
    movq    24(%rsp), %rax      # nl
    cmpq    %rax, %r11
    jge     .p3_j_end

    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx          # k = 0
.p3_k:
    movq    8(%rsp), %rax       # nj
    cmpq    %rax, %rcx
    jge     .p3_k_end

    movq    %r10, %rax
    imulq   8(%rsp), %rax       # i*nj
    addq    %rcx, %rax
    movq    40(%rsp), %rdx      # E base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm1       # E[i,k]

    movq    %rcx, %rax
    imulq   24(%rsp), %rax      # k*nl
    addq    %r11, %rax
    movq    64(%rsp), %rdx      # F base
    leaq    (%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm2       # F[k,j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .p3_k
.p3_k_end:
    movq    %r10, %rax
    imulq   24(%rsp), %rax      # i*nl
    addq    %r11, %rax
    movq    88(%rsp), %rdx      # G base
    leaq    (%rdx,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %r11
    jmp     .p3_j
.p3_j_end:
    incq    %r10
    jmp     .p3_i
.p3_i_end:

    addq    $96, %rsp
    ret
