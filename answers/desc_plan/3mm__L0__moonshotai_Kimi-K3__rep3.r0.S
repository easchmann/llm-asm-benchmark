# mm3.S -- x86-64, GNU as, AT&T syntax, System V AMD64 ABI
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes, in order:
#   E = A * B   (ni x nj = ni x nk  times  nk x nj)
#   F = C * D   (nj x nl = nj x nm  times  nm x nl)
#   G = E * F   (ni x nl = ni x nj  times  nj x nl)
# All matrices row-major.
#
# Vectorization: AVX2, 4 doubles per ymm, across columns (j).  For each
# output element the k-sum runs in strictly ascending k order using a
# separate vmulpd followed by vaddpd (no FMA), so each lane performs the
# exact same ordered rounding sequence as the scalar reference code.
# Unaligned vector moves are used throughout (no alignment assumed).

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Entry stack args are now at:  A=56(%rsp)  B=64(%rsp)  F=72(%rsp)
    #                               C=80(%rsp)  D=88(%rsp)  G=96(%rsp)

    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %rbp          # rbp = nj
    movq    %rcx, %r15          # r15 = nl
    movq    %r9,  %r12          # r12 = E
    movq    72(%rsp), %r13      # r13 = F
    movq    96(%rsp), %r14      # r14 = G
    movq    %r8, -8(%rsp)       # stash nm in red zone (leaf function)

    # ================================================================
    # Product 1: E = A * B        M = ni, N = nj, K = nk
    #   r8  = K (nk)
    #   r9  = Xrow  (current row of A)
    #   r10 = N & -4
    #   r11 = 8*N   (row stride of B and E)
    #   rsi = OUTrow (current row of E)
    #   rdi = i, rcx = j, rax = k, rdx = pY
    # ================================================================
    movq    %rdx, %r8           # K = nk
    movq    56(%rsp), %r9       # Xrow = A
    movq    %rbp, %r10
    andq    $-4, %r10           # vecend = nj & -4
    leaq    (,%rbp,8), %r11     # stride = 8*nj
    movq    %r12, %rsi          # OUTrow = E
    xorq    %rdi, %rdi          # i = 0
.Lp1_i:
    cmpq    %rbx, %rdi
    jge     .Lp1_done
    xorq    %rcx, %rcx          # j = 0
.Lp1_jv:                        # --- vector column loop (4 cols) ---
    cmpq    %r10, %rcx
    jge     .Lp1_jtail
    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0.0
    movq    64(%rsp), %rdx      # B base
    leaq    (%rdx,%rcx,8), %rdx # pY = &B[0][j]
    xorq    %rax, %rax          # k = 0
.Lp1_kv:
    cmpq    %r8, %rax
    jge     .Lp1_kv_done
    vbroadcastsd (%r9,%rax,8), %ymm1    # A[i][k]
    vmovupd (%rdx), %ymm2               # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %r11, %rdx          # pY -> next row of B
    incq    %rax
    jmp     .Lp1_kv
.Lp1_kv_done:
    vmovupd %ymm0, (%rsi,%rcx,8)        # E[i][j..j+3]
    addq    $4, %rcx
    jmp     .Lp1_jv
.Lp1_jtail:                     # --- scalar tail (0..3 cols) ---
    cmpq    %rbp, %rcx
    jge     .Lp1_next
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    64(%rsp), %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorq    %rax, %rax
.Lp1_ks:
    cmpq    %r8, %rax
    jge     .Lp1_ks_done
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lp1_ks
.Lp1_ks_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lp1_jtail
.Lp1_next:
    leaq    (%r9,%r8,8), %r9    # Xrow  += nk
    addq    %r11, %rsi          # OUTrow += nj
    incq    %rdi
    jmp     .Lp1_i
.Lp1_done:

    # ================================================================
    # Product 2: F = C * D        M = nj, N = nl, K = nm
    # ================================================================
    movq    -8(%rsp), %r8       # K = nm
    movq    80(%rsp), %r9       # Xrow = C
    movq    %r15, %r10
    andq    $-4, %r10           # vecend = nl & -4
    leaq    (,%r15,8), %r11     # stride = 8*nl
    movq    %r13, %rsi          # OUTrow = F
    xorq    %rdi, %rdi
.Lp2_i:
    cmpq    %rbp, %rdi
    jge     .Lp2_done
    xorq    %rcx, %rcx
.Lp2_jv:
    cmpq    %r10, %rcx
    jge     .Lp2_jtail
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    88(%rsp), %rdx      # D base
    leaq    (%rdx,%rcx,8), %rdx
    xorq    %rax, %rax
.Lp2_kv:
    cmpq    %r8, %rax
    jge     .Lp2_kv_done
    vbroadcastsd (%r9,%rax,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lp2_kv
.Lp2_kv_done:
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp2_jv
.Lp2_jtail:
    cmpq    %r15, %rcx
    jge     .Lp2_next
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    88(%rsp), %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorq    %rax, %rax
.Lp2_ks:
    cmpq    %r8, %rax
    jge     .Lp2_ks_done
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lp2_ks
.Lp2_ks_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lp2_jtail
.Lp2_next:
    leaq    (%r9,%r8,8), %r9    # Xrow  += nm
    addq    %r11, %rsi          # OUTrow += nl
    incq    %rdi
    jmp     .Lp2_i
.Lp2_done:

    # ================================================================
    # Product 3: G = E * F        M = ni, N = nl, K = nj
    # ================================================================
    movq    %rbp, %r8           # K = nj
    movq    %r12, %r9           # Xrow = E
    movq    %r15, %r10
    andq    $-4, %r10           # vecend = nl & -4
    leaq    (,%r15,8), %r11     # stride = 8*nl
    movq    %r14, %rsi          # OUTrow = G
    xorq    %rdi, %rdi
.Lp3_i:
    cmpq    %rbx, %rdi
    jge     .Lp3_done
    xorq    %rcx, %rcx
.Lp3_jv:
    cmpq    %r10, %rcx
    jge     .Lp3_jtail
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rdx          # F base
    leaq    (%rdx,%rcx,8), %rdx
    xorq    %rax, %rax
.Lp3_kv:
    cmpq    %r8, %rax
    jge     .Lp3_kv_done
    vbroadcastsd (%r9,%rax,8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lp3_kv
.Lp3_kv_done:
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp3_jv
.Lp3_jtail:
    cmpq    %r15, %rcx
    jge     .Lp3_next
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r13, %rdx
    leaq    (%rdx,%rcx,8), %rdx
    xorq    %rax, %rax
.Lp3_ks:
    cmpq    %r8, %rax
    jge     .Lp3_ks_done
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r11, %rdx
    incq    %rax
    jmp     .Lp3_ks
.Lp3_ks_done:
    vmovsd  %xmm0, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lp3_jtail
.Lp3_next:
    leaq    (%r9,%r8,8), %r9    # Xrow  += nj
    addq    %r11, %rsi          # OUTrow += nl
    incq    %rdi
    jmp     .Lp3_i
.Lp3_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3
