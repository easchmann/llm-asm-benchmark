# mm3.S — G = (A*B) * (C*D), computed as E = A*B, F = C*D, G = E*F
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64, GNU as, AT&T syntax.  AVX/AVX2 only, no AVX-512.
#
# All three statements share one kernel: for each row i of a left I x K
# matrix, sweep the output row in chunks of 4 columns (vectorized over j)
# plus a scalar tail; for each output chunk the k loop runs k = 0..K-1 in
# order, adding broadcast(L[i][k]) * R[k][j..j+3] into the accumulator.
# The accumulation order over k is exactly the C reference order for every
# element, so results are bitwise identical.
#
# The kernel is textually expanded three times (macro), so the function
# never performs a call.
#
# Note: each 4-column chunk output is accumulated in registers and stored
# exactly once, writing only the doubles the row actually contains, so no
# store ever runs past the end of the arrays.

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
#   rax = i countdown
#   r9  = output store pointer within the current row
#   r10 = chunk countdown, later scalar-tail byte offset
#   rsi, rdx, rcx, r8 = temporaries
#   ymm0 = accumulator, ymm1 = broadcast left element, ymm2/xmm2 = product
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
900\@:
    movq    %rbp, %r9               # output pointer within this row
    movq    %rdi, %r10
    shrq    $2, %r10                # vector chunk countdown = nv/4
    testq   %r10, %r10
    je      904\@f
901\@:                              # ---- one 4-column vector chunk ----
    vpxor   %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx              # k = 0
    movq    %r9, %rsi
    subq    %rbp, %rsi
    addq    %r11, %rsi              # rsi = right base + chunk byte offset
902\@:                              # k loop (k = 0..K-1, in order)
    vbroadcastsd (%rbx,%rcx,8), %ymm1   # broadcast L[i][k] (left stride K)
    movq    %rcx, %rdx
    imulq   %r14, %rdx              # rdx = k * J
    vmulpd  (%rsi,%rdx,8), %ymm1, %ymm2 # broadcast * right-row elements
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rcx
    cmpq    %r13, %rcx
    jne     902\@b
    vmovupd %ymm0, (%r9)            # store exactly this 4-column chunk
    addq    $32, %r9
    decq    %r10
    jne     901\@b
904\@:                              # ---- scalar tail (0..3 columns) ----
    movq    %rdi, %r10
    shlq    $3, %r10                # tail column byte offset = nv*8
    movq    %r14, %r8
    subq    %rdi, %r8               # tail column count (J - nv)
    testq   %r8, %r8
    je      907\@f
905\@:
    vpxor   %xmm0, %xmm0, %xmm0     # zero accumulator for this column
    xorl    %ecx, %ecx
906\@:                              # k loop (k = 0..K-1, in order)
    vmovsd  (%rbx,%rcx,8), %xmm1    # L[i][k]
    movq    %rcx, %rdx
    imulq   %r14, %rdx
    leaq    (%r11,%rdx,8), %rdx     # right matrix row k
    vmulsd  (%rdx,%r10), %xmm1, %xmm2   # L[i][k] * R[k][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jne     906\@b
    vmovsd  %xmm0, (%r9)            # store exactly one double
    addq    $8, %r9
    addq    $8, %r10
    decq    %r8
    jne     905\@b
907\@:
    leaq    (%rbp,%r14,8), %rbp     # next output row  (stride J*8)
    leaq    (%rbx,%r13,8), %rbx     # next left row    (stride K*8)
    decq    %rax
    jne     900\@b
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
    subq    $96, %rsp               # 5 pushes + 96 = 136 bytes; rsp 16-aligned
                                    # incoming stack args now at 144..184(%rsp)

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
