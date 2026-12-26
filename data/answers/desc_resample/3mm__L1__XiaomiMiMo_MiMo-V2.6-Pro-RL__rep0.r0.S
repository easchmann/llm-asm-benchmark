#
# mm3 -- chained triple matrix multiplication
#
#       E = A * B     ni x nk  *  nk x nj  ->  ni x nj
#       F = C * D     nj x nm  *  nm x nl  ->  nj x nl
#       G = E * F     ni x nj  *  nj x nl  ->  ni x nl
#
# All matrices are row-major: element (i,j) of a matrix with c columns sits
# at index i*c + j.  E and F are used as scratch space.
#
# System V AMD64 arguments:
#       rdi : ni     rsi : nj     rdx : nk     rcx : nl     r8 : nm     r9 : E
#       8(%rsp)  : A        16(%rsp) : B        24(%rsp) : F
#       32(%rsp) : C        40(%rsp) : D        48(%rsp) : G
#
# On entry to the "gemm" macro body below the registers are assigned as
#       r12 : n_i (rows of the result)       r15 : P  (n_i x n_k)
#       r13 : n_j (cols of the result)       rbp : Q  (n_k x n_j)
#       r14 : n_k (inner dimension)          rbx : O  (n_i x n_j)
# The macro only ever reads these six registers, so it is safe to run
# several instances one after the other (with reloaded values).
#

    .text

# ----------------------------------------------------------------------
# kblock -- compute one output row for a run of consecutive columns
#
# in     rcx : &P[row][0]                -> &P[row+1][0] on exit
#        rsi : &O[row][j0]
#        rdx : &Q[0][j0]
#        rdi : cnt (number of columns, >= 1)
#        r13 : n_j   (row stride of O and Q)
#        r14 : n_k
#
#        O[row][j] += sum_k P[row][k] * Q[k][j]
#
# Registers rax is saved and restored, all others are scratch.
# ----------------------------------------------------------------------
    .macro kblock
    pushq   %rax
    movq    %r14, %r9                  # k loop counter
.Lkbk\@:
    vbroadcastsd (%rcx), %ymm5         # P[row][k]
    movq    %rdx, %r8                  # &Q[k][j0]
    movq    %rsi, %r10                 # &O[row][j0]
    movq    %rdi, %rax                 # columns left
.Lkbv\@:
    cmpq    $4, %rax
    jb      .Lkbs\@
    vmovupd (%r10), %ymm0
    vmulpd  (%r8), %ymm5, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r8
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lkbv\@
.Lkbs\@:
    testq   %rax, %rax
    jz      .Lkbn\@
.Lkbr\@:
    vmovsd  (%r10), %xmm0
    vmulsd  (%r8), %xmm5, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    addq    $8, %r8
    addq    $8, %r10
    decq    %rax
    jnz     .Lkbr\@
.Lkbn\@:
    addq    $8, %rcx                   # next row of P
    leaq    (%rdx,%r13,8), %rdx        # next row of Q
    decq    %r9
    jnz     .Lkbk\@
    popq    %rax
    .endm

# ----------------------------------------------------------------------
# gemm -- O = P * Q  (row-major)
#
# Main work: columns come in blocks of 16, rows in pairs.
# Remaining columns (and the last row when n_i is odd) are finished
# with the scalar/vector memory accumulator "kblock".
# ----------------------------------------------------------------------
    .macro gemm

    movq    %r13, %r11
    andq    $-16, %r11                 # columns in complete 16-blocks
    jz      .Lgt\@                     # n_j < 16 : nothing of the fast part
    shlq    $3, %r11                   # byte limit of those blocks
    xorq    %rax, %rax                 # j0 (byte offset)

.Lgj\@:
    movq    %r15, %rcx                 # &P[0][0]
    movq    %rbx, %rsi
    addq    %rax, %rsi                 # &O[0][j0]
    movq    %r12, %rdi
    shrq    $1, %rdi                   # number of complete row pairs
    testq   %rdi, %rdi
    jz      .Lgn\@                     # n_i == 1 : skip the fast part

.Lgi\@:
    leaq    (%rbp,%rax), %r8           # &Q[0][j0]
    leaq    (%rcx,%r14,8), %rdx        # &P[i+1][0]
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3
    vmovapd %ymm0, %ymm4
    vmovapd %ymm0, %ymm5
    vmovapd %ymm0, %ymm6
    vmovapd %ymm0, %ymm7
    movq    %r14, %r10                 # k counter

.Lgk\@:
    vbroadcastsd (%rcx), %ymm8          # P[i][k]
    vbroadcastsd (%rdx), %ymm9          # P[i+1][k]

    vmovupd (%r8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm11
    vaddpd  %ymm11, %ymm0, %ymm0
    vmulpd  %ymm10, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm4, %ymm4

    vmovupd 32(%r8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vmulpd  %ymm10, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5

    vmovupd 64(%r8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm11
    vaddpd  %ymm11, %ymm2, %ymm2
    vmulpd  %ymm10, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6

    vmovupd 96(%r8), %ymm10
    vmulpd  %ymm10, %ymm8, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3
    vmulpd  %ymm10, %ymm9, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7

    addq    $8, %rcx
    addq    $8, %rdx
    leaq    (%r8,%r13,8), %r8          # next row of Q
    decq    %r10
    jnz     .Lgk\@

    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    vmovupd %ymm2, 64(%rsi)
    vmovupd %ymm3, 96(%rsi)
    leaq    (%rsi,%r13,8), %r9
    vmovupd %ymm4, (%r9)
    vmovupd %ymm5, 32(%r9)
    vmovupd %ymm6, 64(%r9)
    vmovupd %ymm7, 96(%r9)

    leaq    (%r9,%r13,8), %rsi          # &O[i+2][j0]
    leaq    (%rcx,%r14,8), %rcx         # &P[i+2][0]
    decq    %rdi
    jnz     .Lgi\@

.Lgn\@:
    addq    $128, %rax
    cmpq    %r11, %rax
    jb      .Lgj\@

# --- the remaining columns (and the last row when n_i is odd) ---------
.Lgt\@:
    movq    %r12, %rax                  # rows left
    movq    %r13, %r11
    andq    $-16, %r11
    shlq    $3, %r11                    # byte offset of the first tail column
    movq    %r15, %rcx                  # &P[0][0]
    leaq    (%rbx,%r11), %rsi           # &O[0][t0]

.Lgr\@:
    movq    %r13, %rdi
    andq    $15, %rdi                   # columns in the tail
    cmpq    $1, %rax
    jne     .Lge\@
    testq   $1, %r12                    # n_i odd ? the last row is the extra one
    jz      .Lge\@
    subq    %r11, %rsi                  # walk it from column 0
    xorq    %r11, %r11
    movq    %r13, %rdi                  # ... over all of its columns
.Lge\@:
    testq   %rdi, %rdi
    jz      .Lgs\@
    leaq    (%rbp,%r11), %rdx           # &Q[0][t0]
    kblock
    leaq    (%rsi,%r13,8), %rsi         # next row of O
    jmp     .Lgm\@
.Lgs\@:
    leaq    (%rcx,%r14,8), %rcx         # no work for this row
    leaq    (%rsi,%r13,8), %rsi
.Lgm\@:
    decq    %rax
    jnz     .Lgr\@

.Lgdone\@:
    .endm

# ----------------------------------------------------------------------
    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp                  # 12 spill slots

    movq    %rdi,   0(%rsp)            # ni
    movq    %rsi,   8(%rsp)            # nj
    movq    %rdx,  16(%rsp)            # nk
    movq    %rcx,  24(%rsp)            # nl
    movq    %r8,   32(%rsp)            # nm
    movq    %r9,   72(%rsp)            # E

    movq    152(%rsp), %rax            # A
    movq    %rax,  40(%rsp)
    movq    160(%rsp), %rax            # B
    movq    %rax,  48(%rsp)
    movq    176(%rsp), %rax            # C
    movq    %rax,  56(%rsp)
    movq    184(%rsp), %rax            # D
    movq    %rax,  64(%rsp)
    movq    168(%rsp), %rax            # F
    movq    %rax,  80(%rsp)
    movq    192(%rsp), %rax            # G
    movq    %rax,  88(%rsp)

    # ---------------- E = A * B ---------------------------------
    movq     0(%rsp), %r12             # ni
    movq     8(%rsp), %r13             # nj
    movq    16(%rsp), %r14             # nk
    movq    40(%rsp), %r15             # A
    movq    48(%rsp), %rbp             # B
    movq    72(%rsp), %rbx             # E
    gemm

    # ---------------- F = C * D ---------------------------------
    movq     8(%rsp), %r12             # nj
    movq    24(%rsp), %r13             # nl
    movq    32(%rsp), %r14             # nm
    movq    56(%rsp), %r15             # C
    movq    64(%rsp), %rbp             # D
    movq    80(%rsp), %rbx             # F
    gemm

    # ---------------- G = E * F ---------------------------------
    movq     0(%rsp), %r12             # ni
    movq    24(%rsp), %r13             # nl
    movq     8(%rsp), %r14             # nj
    movq    72(%rsp), %r15             # E
    movq    80(%rsp), %rbp             # F
    movq    88(%rsp), %rbx             # G
    gemm

    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm3, .-mm3
