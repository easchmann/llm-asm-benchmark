# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of the
# row-major n x n matrix C, where A is a row-major n x m matrix.
#
# System V AMD64: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx.
#
# Register usage:
#   rbx : byte length of the vectorized k-range, (m & -4) * 8
#   rbp : base pointer of A
#   r8  : A row i pointer        (reset to A each row)
#   r9  : C row pointer         (advances by 8*n per row)
#   r10 : A row j pointer       (reset to A for each i, advances by 8*m per j)
#   r11 : j (column index)
#   r12 : 8*n  (C row stride in bytes)
#   r13 : 8*m  (A row stride in bytes)
#   r14 : i (row index)
#   r15 : n
#   ymm2/xmm2: dot-product accumulator, xmm3: temporaries
#   xmm0 = alpha, xmm1 = beta (kept across all loops)

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r9            # r9 = C (row 0 pointer)
    movq    %rcx, %rbp           # rbp = A base
    movq    %rdi, %r15           # r15 = n
    movq    %rdi, %r12
    shlq    $3, %r12             # r12 = 8*n (C row stride)
    movq    %rsi, %r13
    shlq    $3, %r13             # r13 = 8*m (A row stride)
    movq    %rsi, %rax
    andq    $-4, %rax            # m & -4  (largest multiple of 4 <= m)
    shlq    $3, %rax
    movq    %rax, %rbx           # rbx = byte length of vectorized k-range

    xorl    %r14d, %r14d         # i = 0

.Lrow_loop:
    cmpq    %r15, %r14           # i < n ?
    jge     .Ldone

    movq    %rbp, %r8            # r8 = A row i pointer (starts at A each row)
    movq    %rbp, %r10           # r10 = A row j pointer (starts at A for every i)
    xorl    %r11d, %r11d         # j = 0

.Lcol_loop:                      # loop while j <= i (lower triangle, incl. diag)
    vxorpd  %ymm2, %ymm2, %ymm2  # accumulator = 0
    xorl    %eax, %eax           # k = 0 (byte offset into the A rows)

    cmpq    %rbx, %rax           # vector part only if m >= 4
    jae     .Lscalar

.Lvec_loop:
    vmovupd (%r8,%rax), %ymm3
    vmulpd  (%r10,%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rax
    cmpq    %rbx, %rax
    jb      .Lvec_loop

    # reduce the four lanes of ymm2 into a scalar in xmm2.
    # ymm2 = [p0, p1, p2, p3]; after the vaddpd: [p0+p2, p1+p3];
    # a SINGLE vhaddpd then puts the complete sum in lane 0
    # (a second vhaddpd would double the vector part - removed).
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3     # pairwise add of the two 128-bit halves
    vhaddpd %xmm3, %xmm3, %xmm3     # lane 0 = full sum
    vmovsd  %xmm3, %xmm3, %xmm2     # xmm2 = dot product (low 64 bits)

.Lscalar:                        # scalar tail: k from (m & -4) to m
    cmpq    %r13, %rax
    jae     .Ldot_done
.Ltail_loop:
    vmovsd  (%r8,%rax), %xmm3
    vmulsd  (%r10,%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Ltail_loop

.Ldot_done:
    # C[i][j] = alpha * d + beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2             # alpha * d
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3      # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)

    addq    %r13, %r10           # next row j of A
    incq    %r11                 # j++
    cmpq    %r14, %r11
    jle     .Lcol_loop           # continue while j <= i

    addq    %r12, %r9            # next row of C
    incq    %r14                 # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
