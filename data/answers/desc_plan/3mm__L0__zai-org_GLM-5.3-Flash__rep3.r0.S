# mm3.S — G = (A*B) * (C*D), computed as E = A*B, F = C*D, G = E*F
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64, GNU as, AT&T syntax.  AVX/AVX2 only, no AVX-512.
#
# All three statements share the same kernel: for each row i of a left
# I x K matrix, sweep k = 0..K-1 and add broadcast(L[i][k]) * (row k of the
# right K x J matrix) into output row (out row stride = J doubles,
# left row stride = K doubles).  The k loop runs strictly in increasing k
# for every output element (the j dimension is vectorized, never reordered),
# so accumulation order matches the C reference exactly.
#
# The kernel is textually expanded three times (macro), so the function
# never performs a call.

    .text
    .globl  mm3

# ---------------------------------------------------------------
# MM3KERNEL LS, RS, OS, IS, KS, JS
#   Stack-slot offsets (relative to rsp) of:
#     LS = left-matrix base, RS = right-matrix base, OS = output base
#     IS = row count I,  KS = inner size K,  JS = row width J
#
# Register usage inside kernel:
#   rbx = current left-row pointer   (advances K*8 per row)
#   rbp = current output-row pointer (advances J*8 per row)
#   r12 = I, r13 = K, r14 = J, r11 = right-matrix base
#   rdi = nv = J - (J mod 4)   (stable across the whole phase)
#   rax = i countdown, rcx = k index, rdx/rsi/r8/r10 = scratch
# ---------------------------------------------------------------
.macro MM3KERNEL LS, RS, OS, IS, KS, JS
    movq    \LS(%rsp), %rbx
    movq    \RS(%rsp), %r11
    movq    \OS(%rsp), %rbp
    movq    \IS(%rsp), %r12
    movq    \KS(%rsp), %r13
    movq    \JS(%rsp), %r14
    movq    %r14, %rdi
    andq    $-4, %rdi               # nv = J & ~3  (vectorized width)
    movq    %r12, %rax              # i countdown (I >= 1)
991\@:
    vpxor   %ymm0, %ymm0, %ymm0     # row accumulator (row built in regs)
    xorl    %ecx, %ecx              # k = 0
992\@:
    movq    %rcx, %rdx
    imulq   %r14, %rdx              # rdx = k * J
    leaq    (%r11,%rdx,8), %rsi     # right row k base = R + k*J*8
    movq    %rsi, %r8
    vbroadcastsd (%rbx,%rcx,8), %ymm1   # broadcast L[i][k] (left stride K)
    movq    %rdi, %r10
    shrq    $2, %r10                # nv/4 vector iterations
    testq   %r10, %r10
    je      994\@
993\@:
    vmovupd (%r8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %r8
    decq    %r10
    jne     993\@
994\@:
    movq    %r14, %rdx              # scalar tail: J - nv  (0..3 elems)
    subq    %rdi, %rdx
    testq   %rdx, %rdx
    je      996\@
995\@:
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2     # xmm2 = L[i][k] * Rt[j]
    vaddsd  %xmm2, %xmm0, %xmm0     # accumulates into lane 0 of ymm0
    addq    $8, %r8
    decq    %rdx
    jne     995\@
996\@:
    vmovupd %ymm0, (%rbp)
    leaq    (%rbp,%r14,8), %rbp     # next output row  (stride J*8)
    leaq    (%rbx,%r13,8), %rbx     # next left row    (stride K*8)
    decq    %rax
    jne     991\@
.endm

# ---------------------------------------------------------------
mm3:
    # entry: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    #        stack: 8(%rsp)=A 16(%rsp)=B 24(%rsp)=F 32(%rsp)=C 40(%rsp)=D 48(%rsp)=G
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $96, %rsp               # rsp now 16-byte aligned
                                    # incoming stack args at 144..184(%rsp)

    # spill arguments into local slots
    movq    144(%rsp), %rax
    movq    %rax,  (%rsp)           # A
    movq    152(%rsp), %rax
    movq    %rax, 8(%rsp)           # B
    movq    160(%rsp), %rax
    movq    %rax, 32(%rsp)          # F
    movq    168(%rsp), %rax
    movq    %rax, 16(%rsp)          # C
    movq    176(%rsp), %rax
    movq    %rax, 24(%rsp)          # D
    movq    184(%rsp), %rax
    movq    %rax, 40(%rsp)          # G
    movq    %rdi, 48(%rsp)          # ni
    movq    %rsi, 56(%rsp)          # nj
    movq    %rdx, 64(%rsp)          # nk
    movq    %rcx, 72(%rsp)          # nl
    movq    %r8,  80(%rsp)          # nm
    movq    %r9,  88(%rsp)          # E

    # Phase 1: E = A * B      (I=ni, K=nk, J=nj)
    MM3KERNEL 0, 8, 88, 48, 64, 56
    # Phase 2: F = C * D      (I=nj, K=nm, J=nl)
    MM3KERNEL 16, 24, 32, 56, 80, 72
    # Phase 3: G = E * F      (I=ni, K=nj, J=nl)
    MM3KERNEL 88, 32, 40, 48, 56, 72

    vzeroupper
    addq    $96, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
