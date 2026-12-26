# ---------------------------------------------------------------------------
# mm3(long ni, long nj, long nk, long nl, long nm,
#     double *E, const double *A, const double *B,
#     double *F, const double *C, const double *D,
#     double *G)
#
#   E = A(ni x nk) * B(nk x nj)          [scratch]
#   F = C(nj x nm) * D(nm x nl)          [scratch]
#   G = E(ni x nj) * F(nj x nl)          [output]
#
# All matrices are row-major.  E, F and G are zeroed before being filled, and
# every accumulation runs over the contraction index in ascending order, so the
# arithmetic matches the textbook triple loop.  The inner loops are vectorised
# over the contiguous (row-major) dimension with AVX (4 doubles/ymm), with SSE2
# sized tails for the remaining 2 and 1 elements.
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.  No external calls.
# ---------------------------------------------------------------------------

        .text

# ---------------------------------------------------------------------------
# Inner kernel, used three times:
#     for (i = 0; i < cnt; i++) dest[i] += scalar * src[i];
# In :  %rdi = dest, %rsi = src, %r10 = cnt (>= 0)
#       %ymm0 = scalar broadcast to 4 double lanes (low 128 bits = 2 copies)
# Out:  dest updated
# Clobbers: %rax, %r11, %ymm1..%ymm4
# ---------------------------------------------------------------------------
        .macro  MULACC
        xorq    %rax, %rax              # element index
        movq    %r10, %r11
        shrq    $3, %r11                # cnt / 8
        testq   %r11, %r11
        jz      2f
        .p2align 4
1:      vmovupd  (%rsi,%rax,8), %ymm1
        vmovupd  32(%rsi,%rax,8), %ymm2
        vmovupd  (%rdi,%rax,8), %ymm3
        vmovupd  32(%rdi,%rax,8), %ymm4
        vmulpd   %ymm0, %ymm1, %ymm1
        vmulpd   %ymm0, %ymm2, %ymm2
        vaddpd   %ymm3, %ymm1, %ymm1
        vaddpd   %ymm4, %ymm2, %ymm2
        vmovupd  %ymm1, (%rdi,%rax,8)
        vmovupd  %ymm2, 32(%rdi,%rax,8)
        addq     $8, %rax
        decq     %r11
        jnz      1b
2:      movq     %r10, %r11
        testq    $4, %r11
        jz       3f
        vmovupd  (%rsi,%rax,8), %ymm1
        vmovupd  (%rdi,%rax,8), %ymm2
        vmulpd   %ymm0, %ymm1, %ymm1
        vaddpd   %ymm2, %ymm1, %ymm1
        vmovupd  %ymm1, (%rdi,%rax,8)
        addq     $4, %rax
3:      movq     %r10, %r11
        testq    $2, %r11
        jz       4f
        vmovupd  (%rsi,%rax,8), %xmm1
        vmovupd  (%rdi,%rax,8), %xmm2
        vmulpd   %xmm0, %xmm1, %xmm1
        vaddpd   %xmm2, %xmm1, %xmm1
        vmovupd  %xmm1, (%rdi,%rax,8)
        addq     $2, %rax
4:      movq     %r10, %r11
        testq    $1, %r11
        jz       5f
        vmovsd   (%rsi,%rax,8), %xmm1
        vmovsd   (%rdi,%rax,8), %xmm2
        vmulsd   %xmm0, %xmm1, %xmm1
        vaddsd   %xmm2, %xmm1, %xmm1
        vmovsd   %xmm1, (%rdi,%rax,8)
5:
        .endm

        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp              # keeps %rsp 16-byte aligned

        # ---- save the arguments into our stack frame --------------------
        # frame: [rsp+0, rsp+95] holds the twelve arguments;
        # caller's arguments 7..12 live at [rsp+160] .. [rsp+200]
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E
        movq    160(%rsp), %rax
        movq    %rax, 48(%rsp)          # A
        movq    168(%rsp), %rax
        movq    %rax, 56(%rsp)          # B
        movq    176(%rsp), %rax
        movq    %rax, 64(%rsp)          # F
        movq    184(%rsp), %rax
        movq    %rax, 72(%rsp)          # C
        movq    192(%rsp), %rax
        movq    %rax, 80(%rsp)          # D
        movq    200(%rsp), %rax
        movq    %rax, 88(%rsp)          # G

        cld

        # =================================================================
        # Phase 1:  E(i,nj) = A(i,nk) * B(nk,nj)
        #           E[i][j] += A[i][k] * B[k][j]
        # =================================================================
        movq    0(%rsp), %rcx
        imulq   8(%rsp), %rcx           # ni * nj
        movq    40(%rsp), %rdi
        xorl    %eax, %eax
        rep     stosq                   # zero E

        movq    48(%rsp), %rbx          # A row pointer
        movq    56(%rsp), %r12          # B base
        movq    40(%rsp), %rbp          # E row pointer
        movq    8(%rsp), %r15           # nj
        movq    0(%rsp), %r13           # i counter
        testq   %r13, %r13
        jz      .L1done
.L1i:
        movq    16(%rsp), %r14          # k counter
        movq    %rbx, %rcx              # a_ptr = &A[i][0]
        movq    %r12, %rdx              # b_ptr = &B[0][0]
        testq   %r14, %r14
        jz      .L1nexti
.L1k:
        vmovsd  (%rcx), %xmm0           # A[i][k]
        vbroadcastsd %xmm0, %ymm0
        movq    %rbp, %rdi              # dest = &E[i][0]
        movq    %rdx, %rsi              # src  = &B[k][0]
        movq    %r15, %r10              # cnt  = nj
        MULACC
        addq    $8, %rcx                # ++a_ptr
        leaq    (%rdx,%r15,8), %rdx     # b_ptr += nj
        decq    %r14
        jnz     .L1k
.L1nexti:
        movq    16(%rsp), %r14          # nk
        leaq    (%rbx,%r14,8), %rbx     # next A row
        leaq    (%rbp,%r15,8), %rbp     # next E row
        decq    %r13
        jnz     .L1i
.L1done:

        # =================================================================
        # Phase 2:  F(j,nl) = C(j,nm) * D(nm,nl)
        #           F[j][l] += C[j][m] * D[m][l]
        # =================================================================
        movq    8(%rsp), %rcx
        imulq   24(%rsp), %rcx          # nj * nl
        movq    64(%rsp), %rdi
        xorl    %eax, %eax
        rep     stosq                   # zero F

        movq    72(%rsp), %rbx          # C row pointer
        movq    80(%rsp), %r12          # D base
        movq    64(%rsp), %rbp          # F row pointer
        movq    24(%rsp), %r15          # nl
        movq    8(%rsp), %r13           # j counter
        testq   %r13, %r13
        jz      .L2done
.L2j:
        movq    32(%rsp), %r14          # m counter
        movq    %rbx, %rcx              # c_ptr = &C[j][0]
        movq    %r12, %rdx              # d_ptr = &D[0][0]
        testq   %r14, %r14
        jz      .L2nextj
.L2m:
        vmovsd  (%rcx), %xmm0           # C[j][m]
        vbroadcastsd %xmm0, %ymm0
        movq    %rbp, %rdi              # dest = &F[j][0]
        movq    %rdx, %rsi              # src  = &D[m][0]
        movq    %r15, %r10              # cnt  = nl
        MULACC
        addq    $8, %rcx                # ++c_ptr
        leaq    (%rdx,%r15,8), %rdx     # d_ptr += nl
        decq    %r14
        jnz     .L2m
.L2nextj:
        movq    32(%rsp), %r14          # nm
        leaq    (%rbx,%r14,8), %rbx     # next C row
        leaq    (%rbp,%r15,8), %rbp     # next F row
        decq    %r13
        jnz     .L2j
.L2done:

        # =================================================================
        # Phase 3:  G(i,nl) = E(i,nj) * F(j,nl)
        #           G[i][l] += E[i][j] * F[j][l]
        # =================================================================
        movq    0(%rsp), %rcx
        imulq   24(%rsp), %rcx          # ni * nl
        movq    88(%rsp), %rdi
        xorl    %eax, %eax
        rep     stosq                   # zero G

        movq    40(%rsp), %rbx          # E row pointer
        movq    64(%rsp), %r12          # F base
        movq    88(%rsp), %rbp          # G row pointer
        movq    24(%rsp), %r15          # nl
        movq    0(%rsp), %r13           # i counter
        testq   %r13, %r13
        jz      .L3done
.L3i:
        movq    8(%rsp), %r14           # j counter
        movq    %rbx, %rcx              # e_ptr = &E[i][0]
        movq    %r12, %rdx              # f_ptr = &F[0][0]
        testq   %r14, %r14
        jz      .L3nexti
.L3j:
        vmovsd  (%rcx), %xmm0           # E[i][j]
        vbroadcastsd %xmm0, %ymm0
        movq    %rbp, %rdi              # dest = &G[i][0]
        movq    %rdx, %rsi              # src  = &F[j][0]
        movq    %r15, %r10              # cnt  = nl
        MULACC
        addq    $8, %rcx                # ++e_ptr
        leaq    (%rdx,%r15,8), %rdx     # f_ptr += nl
        decq    %r14
        jnz     .L3j
.L3nexti:
        movq    8(%rsp), %r14           # nj
        leaq    (%rbx,%r14,8), %rbx     # next E row
        leaq    (%rbp,%r15,8), %rbp     # next G row
        decq    %r13
        jnz     .L3i
.L3done:

        vzeroupper

        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
