# mm3.S
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes: E = A(ni x nk) * B(nk x nj)   [E used as scratch]
#           F = C(nj x nm) * D(nm x nl)   [F used as scratch]
#           G = E(ni x nj) * F(nj x nl)   [G = output]
#
# All three products are computed as "gaxpy" (row-times-matrix):
#   row i of result = sum over contraction index k of X(i,k) * Y(k,:)
# The innermost loop over the result row is vectorized with AVX
# (4 doubles per ymm), with a scalar tail for the remainder.
#
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX/AVX2 only.

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function

# ---------------------------------------------------------------------------
# Macro GAXPY:  Res = X * Y
#
# Inputs (must be set up before each use):
#   %r10 = number of rows of X / Res
#   %r11 = number of columns of Y / Res
#   %r12 = contraction dimension (columns of X = rows of Y)
#   %r13 = X pointer  (row-major, r x contr; consumed linearly)
#   %r14 = Y pointer  (row-major, contr x cols)
#   %r15 = Res pointer(row-major, rows x cols)
#
# Clobbers: %rax %rbx %rcx %rdx %rsi %rdi %r8 %r9
#           %xmm0 %xmm1 %ymm0 %ymm1 %ymm2
# Preserves: %r10-%r15
# ---------------------------------------------------------------------------
.macro GAXPY
    mov    %r15, %rbx                 # rbx = Res row base for current i
    mov    %r10, %r8                  # r8 = i (rows remaining)
.Li\@:
    # ---- zero the Res row -------------------------------------------------
    mov    %r11, %rax
    mov    %rax, %r9
    and    $3, %r9                    # r9 = cols & 3   (scalar tail count)
    shr    $2, %rax                   # rax = cols >> 2 (vector chunk count)
    mov    %rbx, %rsi
    vxorpd %ymm0, %ymm0, %ymm0
    test   %rax, %rax
    jz     .Lzr\@
.Lzc\@:
    vmovupd %ymm0, (%rsi)
    add    $32, %rsi
    dec    %rax
    jnz    .Lzc\@
.Lzr\@:
    test   %r9, %r9
    jz     .Lzd\@
.Lzs\@:
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add    $8, %rsi
    dec    %r9
    jnz    .Lzs\@
.Lzd\@:
    # ---- Res row += sum_k X(i,k) * Y(k,:) ---------------------------------
    mov    %r12, %rcx                 # rcx = k (contraction counter)
    mov    %r14, %rdx                 # rdx = &Y[k][0]
.Lk\@:
    vmovsd (%r13), %xmm0              # xmm0 = X(i,k) = a
    add    $8, %r13
    vbroadcastsd %xmm0, %ymm2         # ymm2 = {a,a,a,a}  (AVX2)
    mov    %rdx, %rdi                 # rdi = &Y[k][0]
    mov    %rbx, %rsi                 # rsi = &Res[i][0]
    mov    %r11, %rax
    mov    %rax, %r9
    and    $3, %r9                    # scalar tail count
    shr    $2, %rax                   # vector chunk count
    test   %rax, %rax
    jz     .Lkr\@
.Lkc\@:
    vmovupd (%rdi), %ymm1             # Y[k][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1        # a * Y[k][j..j+3]
    vaddpd (%rsi), %ymm1, %ymm1       # += Res[i][j..j+3]
    vmovupd %ymm1, (%rsi)
    add    $32, %rdi
    add    $32, %rsi
    dec    %rax
    jnz    .Lkc\@
.Lkr\@:
    test   %r9, %r9
    jz     .Lkd\@
.Lks\@:
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1        # a * Y[k][j]
    vaddsd (%rsi), %xmm1, %xmm1       # += Res[i][j]
    vmovsd %xmm1, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %r9
    jnz    .Lks\@
.Lkd\@:
    lea    (%rdx,%r11,8), %rdx        # advance to Y row k+1
    dec    %rcx
    jnz    .Lk\@
    lea    (%rbx,%r11,8), %rbx        # advance to Res row i+1
    dec    %r8
    jnz    .Li\@
.endm

# ---------------------------------------------------------------------------
mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $56, %rsp                  # keeps %rsp 16-byte aligned; locals below

    # Save register-passed arguments (all of rdi..r9 are clobbered later):
    #   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
    # Stack args (rbp-relative): A=16(%rbp) B=24(%rbp) F=32(%rbp)
    #                            C=40(%rbp) D=48(%rbp) G=56(%rbp)
    mov    %r9,  -48(%rbp)            # E
    mov    %rcx, -56(%rbp)            # nl
    mov    %r8,  -64(%rbp)            # nm
    mov    %rdi, -72(%rbp)            # ni
    mov    %rsi, -80(%rbp)            # nj
    mov    %rdx, -88(%rbp)            # nk

    # ---- Step 1: E = A(ni x nk) * B(nk x nj) ----
    mov    -72(%rbp), %r10            # rows  = ni
    mov    -80(%rbp), %r11            # cols  = nj
    mov    -88(%rbp), %r12            # contr = nk
    mov    16(%rbp), %r13             # X = A
    mov    24(%rbp), %r14             # Y = B
    mov    -48(%rbp), %r15            # Res = E
    GAXPY

    # ---- Step 2: F = C(nj x nm) * D(nm x nl) ----
    mov    -80(%rbp), %r10            # rows  = nj
    mov    -56(%rbp), %r11            # cols  = nl
    mov    -64(%rbp), %r12            # contr = nm
    mov    40(%rbp), %r13             # X = C
    mov    48(%rbp), %r14             # Y = D
    mov    32(%rbp), %r15             # Res = F
    GAXPY

    # ---- Step 3: G = E(ni x nj) * F(nj x nl) ----
    mov    -72(%rbp), %r10            # rows  = ni
    mov    -56(%rbp), %r11            # cols  = nl
    mov    -80(%rbp), %r12            # contr = nj
    mov    -48(%rbp), %r13            # X = E (scratch result of step 1)
    mov    32(%rbp), %r14             # Y = F (scratch result of step 2)
    mov    56(%rbp), %r15             # Res = G
    GAXPY

    add    $56, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
