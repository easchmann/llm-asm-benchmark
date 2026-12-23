# -------------------------------------------------------------------------
# gemver — x86-64 assembly (AT&T syntax, GNU assembler), System V AMD64 ABI
#
#   void gemver(long n, double alpha, double beta, double *A,
#               const double *u1, const double *v1,
#               const double *u2, const double *v2,
#               double *w, double *x, const double *y, const double *z);
#
# Arguments:
#   n     : %rdi          alpha : %xmm0       beta : %xmm1
#   A     : %rsi          u1    : %rdx        v1   : %rcx
#   u2    : %r8           v2    : %r9
#   w     :  8(%rsp)      x     : 16(%rsp)    y    : 24(%rsp)
#   z     : 32(%rsp)
#                          (all offsets at function entry)
#
# A is row major: A[i*n + j].
#
# Everything is written so that, for every element, the sequence of IEEE
# double operations is the same as in the source code (no reassociation,
# no FMA), hence the results are bit identical to the C code.
# Only SSE2/AVX encodings are used (no AVX2/AVX-512).
# -------------------------------------------------------------------------

        .text
        .p2align 4,,15
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        # Local stack layout:
        #   0(%rsp) = alpha,  8(%rsp) = beta,  16(%rsp) = n
        #  24(%rsp) = w,     32(%rsp) = x,     40(%rsp) = y,  48(%rsp) = z
        # The incoming stack arguments are now at 120/128/136/144(%rsp).
        movq    %rdi, 16(%rsp)                  # n
        movsd   %xmm0, 0(%rsp)                  # alpha
        movsd   %xmm1, 8(%rsp)                  # beta
        movq    120(%rsp), %rax
        movq    %rax, 24(%rsp)                  # w
        movq    128(%rsp), %rax
        movq    %rax, 32(%rsp)                  # x
        movq    136(%rsp), %rax
        movq    %rax, 40(%rsp)                  # y
        movq    144(%rsp), %rax
        movq    %rax, 48(%rsp)                  # z

        movq    %rdi, %rbp
        shlq    $3, %rbp                        # rbp = 8*n = row stride

        # ---------------------------------------------------------------
        # Phase 1:  for i: for j: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
        # ---------------------------------------------------------------
        movq    %rsi, %r12                      # A: running row pointer
        movq    %rdx, %r13                      # u1
        movq    %r8,  %r14                      # u2
        movq    %rcx, %r15                      # v1
        movq    %r9,  %rbx                      # v2
        movq    %rdi, %r10                      # rows left
.L1_row:
        vbroadcastsd (%r13), %ymm1              # u1[i]
        vbroadcastsd (%r14), %ymm2              # u2[i]
        xorq    %rax, %rax                      # byte offset inside the row
        movq    %rdi, %rcx                      # columns left
        cmpq    $4, %rcx
        jb      .L1_tail
        .p2align 4
.L1_vec:
        vmovupd  (%r15,%rax), %ymm3             # v1[j..j+3]
        vmulpd   %ymm1, %ymm3, %ymm3            # u1[i]*v1[j]
        vmovupd  (%rbx,%rax), %ymm4             # v2[j..j+3]
        vmulpd   %ymm2, %ymm4, %ymm4            # u2[i]*v2[j]
        vaddpd   (%r12,%rax), %ymm3, %ymm0      # A + u1*v1
        vaddpd   %ymm4, %ymm0, %ymm0            # (A + u1*v1) + u2*v2
        vmovupd  %ymm0, (%r12,%rax)
        addq     $32, %rax
        subq     $4, %rcx
        cmpq     $4, %rcx
        jae      .L1_vec
.L1_tail:
        testq    %rcx, %rcx
        jz       .L1_next
.L1_tail_loop:
        vmovsd   (%r15,%rax), %xmm3
        vmulsd   %xmm1, %xmm3, %xmm3
        vmovsd   (%rbx,%rax), %xmm4
        vmulsd   %xmm2, %xmm4, %xmm4
        vaddsd   (%r12,%rax), %xmm3, %xmm0
        vaddsd   %xmm4, %xmm0, %xmm0
        vmovsd   %xmm0, (%r12,%rax)
        addq     $8, %rax
        decq     %rcx
        jnz      .L1_tail_loop
.L1_next:
        addq     %rbp, %r12                     # next row of A
        addq     $8, %r13
        addq     $8, %r14
        decq     %r10
        jnz      .L1_row

        # ---------------------------------------------------------------
        # Phase 2:  for i: for j: x[i] += beta * A[j*n + i] * y[j]
        # Loops are exchanged (j outside, i inside) so that A and x are
        # streamed with unit stride.  For every i the additions still
        # happen in the order j = 0 .. n-1, so values are identical.
        # ---------------------------------------------------------------
        movq    %rsi, %r12                      # A: running row pointer
        movq    32(%rsp), %r13                  # x
        movq    40(%rsp), %r14                  # y
        vbroadcastsd 8(%rsp), %ymm2             # beta
        movq    16(%rsp), %rdi
        movq    %rdi, %r10                      # j counter
.L2_col:
        vbroadcastsd (%r14), %ymm6              # y[j]
        xorq    %rax, %rax
        movq    %rdi, %rcx
        cmpq    $4, %rcx
        jb      .L2_tail
        .p2align 4
.L2_vec:
        vmovupd  (%r12,%rax), %ymm3             # A[j*n + i..]
        vmulpd   %ymm2, %ymm3, %ymm3            # beta * A
        vmulpd   %ymm6, %ymm3, %ymm3            # (beta*A) * y[j]
        vaddpd   (%r13,%rax), %ymm3, %ymm3      # x[i] + ...
        vmovupd  %ymm3, (%r13,%rax)
        addq     $32, %rax
        subq     $4, %rcx
        cmpq     $4, %rcx
        jae      .L2_vec
.L2_tail:
        testq    %rcx, %rcx
        jz       .L2_next
.L2_tail_loop:
        vmovsd   (%r12,%rax), %xmm3
        vmulsd   %xmm2, %xmm3, %xmm3
        vmulsd   %xmm6, %xmm3, %xmm3
        vaddsd   (%r13,%rax), %xmm3, %xmm3
        vmovsd   %xmm3, (%r13,%rax)
        addq     $8, %rax
        decq     %rcx
        jnz      .L2_tail_loop
.L2_next:
        addq     %rbp, %r12                     # next row of A (j++)
        addq     $8, %r14                       # next y[j]
        decq     %r10
        jnz      .L2_col

        # ---------------------------------------------------------------
        # Phase 3:  for i: x[i] += z[i]
        # ---------------------------------------------------------------
        movq    32(%rsp), %r12                  # x
        movq    48(%rsp), %r13                  # z
        xorq    %rax, %rax
        movq    %rdi, %rcx
        cmpq    $4, %rcx
        jb      .L3_tail
        .p2align 4
.L3_vec:
        vmovupd  (%r12,%rax), %ymm0
        vaddpd   (%r13,%rax), %ymm0, %ymm0
        vmovupd  %ymm0, (%r12,%rax)
        addq     $32, %rax
        subq     $4, %rcx
        cmpq     $4, %rcx
        jae      .L3_vec
.L3_tail:
        testq    %rcx, %rcx
        jz       .L4_begin
.L3_tail_loop:
        vmovsd   (%r12,%rax), %xmm0
        vaddsd   (%r13,%rax), %xmm0, %xmm0
        vmovsd   %xmm0, (%r12,%rax)
        addq     $8, %rax
        decq     %rcx
        jnz      .L3_tail_loop

        # ---------------------------------------------------------------
        # Phase 4:  for i: for j: w[i] += alpha * A[i*n + j] * x[j]
        #
        # Four rows are handled together with one ymm accumulator per
        # column loop (so every w[i] still accumulates in j = 0..n-1
        # order, exactly like the C reference).  The four A elements of a
        # column are fetched with scalar loads from the four rows and
        # shuffled into a vector.
        # ---------------------------------------------------------------
.L4_begin:
        movq    16(%rsp), %rdi
        movq    %rsi, %r12                      # A pointer (first row of block)
        movq    32(%rsp), %r13                  # x
        movq    24(%rsp), %r14                  # w: running pointer
        vbroadcastsd 0(%rsp), %ymm1             # alpha
        leaq    (%rbp,%rbp,2), %r8              # r8  = 3*stride
        movq    %rbp, %r15
        shlq    $2, %r15                        # r15 = 4*stride
        movq    %rdi, %r10                      # rows left
.L4_block:
        cmpq    $4, %r10
        jb      .L4_tail
        vmovupd  (%r14), %ymm0                  # w[i0 .. i0+3]
        movq     %r12, %r9                      # column pointer
        movq     %r13, %r11                     # x pointer
        movq     %rdi, %rcx                     # columns left
        .p2align 4
.L4_j:
        vmovsd   (%r9), %xmm2                   # A[i0  ][j]
        vmovsd   (%r9,%rbp), %xmm3              # A[i0+1][j]
        vmovsd   (%r9,%rbp,2), %xmm4            # A[i0+2][j]
        vmovsd   (%r9,%r8), %xmm5               # A[i0+3][j]
        vunpcklpd %xmm3, %xmm2, %xmm2           # (A(i0), A(i0+1))
        vunpcklpd %xmm5, %xmm4, %xmm4           # (A(i0+2), A(i0+3))
        vinsertf128 $1, %xmm4, %ymm2, %ymm2     # 4 A elements
        vmulpd   %ymm1, %ymm2, %ymm2            # alpha * A
        vbroadcastsd (%r11), %ymm3              # x[j]
        vmulpd   %ymm3, %ymm2, %ymm2            # (alpha*A) * x[j]
        vaddpd   %ymm2, %ymm0, %ymm0            # w += ...
        addq     $8, %r9
        addq     $8, %r11
        decq     %rcx
        jnz      .L4_j
        vmovupd  %ymm0, (%r14)
        addq     %r15, %r12                     # next block of 4 rows
        addq     $32, %r14
        subq     $4, %r10
        jnz      .L4_block
        # r10 == 0 falls through to the tail test below

.L4_tail:
        testq    %r10, %r10
        jz       .L4_done
.L4_row:
        vmovsd   (%r14), %xmm0                  # w[i]
        movq     %r12, %r9
        movq     %r13, %r11
        movq     %rdi, %rcx
        .p2align 4
.L4_j1:
        vmovsd   (%r9), %xmm2                   # A[i][j]
        vmulsd   %xmm1, %xmm2, %xmm2            # alpha * A
        vmulsd   (%r11), %xmm2, %xmm2           # (alpha*A) * x[j]
        vaddsd   %xmm2, %xmm0, %xmm0
        addq     $8, %r9
        addq     $8, %r11
        decq     %rcx
        jnz      .L4_j1
        vmovsd   %xmm0, (%r14)
        addq     $8, %r14                       # next w row
        addq     %rbp, %r12                     # next A row
        decq     %r10
        jnz      .L4_row

.L4_done:
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
