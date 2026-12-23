# =====================================================================
# void syrk(long n, long m, double alpha, double beta, double *C,
#           const double *A)
#
#   for (i = 0; i < n; i++) {
#       for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#       for (k = 0; k < m; k++)
#           for (j = 0; j <= i; j++)
#               C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
#   }
#
# Implementation notes:
#  * Uses ONLY SSE2 instructions (present on every x86-64), so no
#    runtime instruction-support issue can occur (no VEX/AVX/AVX2).
#  * Vectorized 4 doubles at a time across j.  Each C element still
#    sees exactly the same rounded operations in the same order as
#    the scalar reference: C *= beta (one rounding), then for each k
#    in increasing order: t = round(alpha*A[i][k]); C += round(t*
#    A[j][k]).  Hence results are bit-identical to the C reference.
#  * For a 4-column block (j0..j0+3) the beta-scaled C values are
#    held in two xmm accumulators across the whole k loop, so each C
#    value is loaded once and stored once.  A[j][k] has stride m in j
#    and is collected per k with four 8-byte (movsd) loads that are
#    packed lane-wise (unpcklpd).  Each block walks 4 A rows with
#    plain sequential loads (perfectly prefetchable), so no gather
#    instructions are needed.
#  * Rows are processed in blocks of 4 columns; up to 3 leftover
#    columns are handled with an exactly equivalent scalar kernel.
#  * Stores never touch j > i (j-walk stays within 0..i).
#  * System V AMD64 ABI, GNU assembler, AT&T syntax.  Leaf function:
#    saves/restores rbx, rbp, r12-r15, calls nothing.
# =====================================================================

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    pushq   %rbx                    # callee-saved regs used below
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %rbx              # rbx = m
    movq    %rdx, %r13              # r13 = C
    movq    %rcx, %r14              # r14 = A
    unpcklpd %xmm1, %xmm1           # xmm1 = {beta, beta}
    # xmm0 keeps alpha in lane 0 for the whole function

    xorl    %r15d, %r15d            # r15 = i = 0
.Lrow:
    cmpq    %r12, %r15
    jae     .Ldone

    # ---- row bases ----
    movq    %r15, %rax
    imulq   %r12, %rax              # i * n
    leaq    (%r13,%rax,8), %r9      # r9  = C + i*n  (row base, doubles)
    movq    %r9, %rdi               # rdi = column walk pointer

    # ---- split the i+1 columns of this row into blocks / remainder ----
    leaq    1(%r15), %rdx           # count = i + 1
    movq    %rdx, %rbp
    shrq    $2, %rbp                # rbp = number of full 4-column blocks
    movq    %r9, %rdi               # rdi = row base again (before r9 is reused)
    movq    %rdx, %r9
    andq    $3, %r9                 # r9 = remainder columns (0..3)

    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%rax,8), %rsi     # rsi = A + 8*i*m  (row i of A, bytes)

    xorl    %r8d, %r8d              # r8 = j0 (first column of current block)

    testq   %rbp, %rbp
    jz      .Lrem

    # ================= 4-column block, k innermost =================
.Lblk:
    movq    %r8, %rax
    imulq   %rbx, %rax              # rax = j0 * m
    leaq    (%r14,%rax,8), %r10     # r10 = A + 8*(j0+0)*m   (row j0)
    leaq    (%r10,%rbx,8), %rdx     # rdx = row j0+1
    leaq    (%rdx,%rbx,8), %rcx     # rcx = row j0+2
    leaq    (%rcx,%rbx,8), %r11     # r11 = row j0+3

    # accumulator = beta * C[i][j0..j0+1], beta * C[i][j0+2..j0+3]
    movupd  (%rdi), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  16(%rdi), %xmm3
    mulpd   %xmm1, %xmm3

    xorl    %eax, %eax              # k = 0
.Lk4:
    movsd   (%rsi,%rax,8), %xmm4    # A[i*m+k]
    mulsd   %xmm0, %xmm4            # t = alpha * A[i][k]      (rounded)
    unpcklpd %xmm4, %xmm4           # {t, t}
    movsd   (%r10,%rax,8), %xmm5    # A[j0+0][k]
    movsd   (%rdx,%rax,8), %xmm6    # A[j0+1][k]
    unpcklpd %xmm6, %xmm5           # {A[j0][k], A[j0+1][k]}
    mulpd   %xmm4, %xmm5            # t * A[j][k]              (rounded)
    addpd   %xmm5, %xmm2            # C[i][j] += ... in increasing k order
    movsd   (%rcx,%rax,8), %xmm5    # A[j0+2][k]
    movsd   (%r11,%rax,8), %xmm6    # A[j0+3][k]
    unpcklpd %xmm6, %xmm5
    mulpd   %xmm4, %xmm5
    addpd   %xmm5, %xmm3
    addq    $1, %rax
    cmpq    %rbx, %rax
    jb      .Lk4

    movupd  %xmm2, (%rdi)
    movupd  %xmm3, 16(%rdi)
    addq    $32, %rdi               # next block start
    addq    $4, %r8                 # j0 += 4
    subq    $1, %rbp
    jnz     .Lblk

    # ================= 1..3 leftover columns, scalar =================
.Lrem:
    testq   %r9, %r9
    jz      .Lnextrow
.Lremel:
    movsd   (%rdi), %xmm2           # acc = C[i][j]
    mulsd   %xmm1, %xmm2            # C *= beta   (lane0 = beta)
    movq    %r8, %rax
    imulq   %rbx, %rax              # rax = j * m
    leaq    (%r14,%rax,8), %r10     # r10 = A + 8*j*m  (row j)
    xorl    %ecx, %ecx              # k = 0
.Lk1:
    movsd   (%rsi,%rcx,8), %xmm4    # A[i][k]
    mulsd   %xmm0, %xmm4            # t = alpha * A[i][k]
    movsd   (%r10,%rcx,8), %xmm5    # A[j][k]
    mulsd   %xmm4, %xmm5            # t * A[j][k]
    addsd   %xmm5, %xmm2
    addq    $1, %rcx
    cmpq    %rbx, %rcx
    jb      .Lk1
    movsd   %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $1, %r8
    subq    $1, %r9
    jnz     .Lremel

.Lnextrow:
    addq    $1, %r15
    jmp     .Lrow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack, "", @progbits
