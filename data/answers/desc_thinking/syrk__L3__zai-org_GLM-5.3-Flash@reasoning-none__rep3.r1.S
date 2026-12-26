# ============================================================================
#  void syrk(long n, long m, double alpha, double beta, double *C,
#            const double *A)
#
#  C = beta*C + alpha*A*A^T on the lower triangle of C (j <= i, diagonal
#  included); entries with j > i are left completely unchanged.
#  Row-major layout: element (r,c) of a matrix with k columns is at
#  index r*k + c.  C is n x n, A is n x m; n, m >= 1 are runtime values.
#
#  For every row i the columns 0..i are evaluated as
#      C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C_old[i][j].
#  Columns are processed four at a time whenever possible: one vectorized
#  k-loop computes the four dot products simultaneously (two independent
#  4-lane accumulator chains per column) and a lane-correct reduction maps
#  each dot product to its own column.  The remaining (i+1) mod 4 columns
#  use a single-column, k-vectorized dot product and a scalar store.
#  All scalar k-remainder accumulators are initialised only after the YMM
#  loops have finished, so no vector load can clobber them (the low 128
#  bits of YMM0..YMM3 alias XMM0..XMM3).
#
#  GNU assembler, AT&T syntax, x86-64 System V, Linux.
#  AVX/SSE2 instructions only (no FMA3, no AVX-512).  No calls.  PIC-safe.
#
#  call-id: 999864
# ============================================================================

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function

# Stack frame (rsp-relative after the prologue):
#    0(%rsp)    alpha
#    8(%rsp)    beta
#   16(%rsp)    the four dot products of the current 4-column block
#   48(%rsp)    the four scalar tail sums of the current block
#   80(%rsp)    base address of A
#   88(%rsp)    saved %ymm8 .. %ymm15 (256 bytes)
syrk:
        endbr64
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $344, %rsp

        vmovsd  %xmm0, (%rsp)           # alpha
        vmovsd  %xmm1, 8(%rsp)          # beta
        vmovups %ymm8,  88(%rsp)
        vmovups %ymm9,  120(%rsp)
        vmovups %ymm10, 152(%rsp)
        vmovups %ymm11, 184(%rsp)
        vmovups %ymm12, 216(%rsp)
        vmovups %ymm13, 248(%rsp)
        vmovups %ymm14, 280(%rsp)
        vmovups %ymm15, 312(%rsp)

# ----------------------------- loop bounds ---------------------------------
        movq    %rsi, %rax              # 8*(m & ~7): end of the 8-wide k loop
        andq    $-8, %rax
        shlq    $3, %rax
        movq    %rax, %r12
        movq    %rsi, %rax              # 8*(m & ~3): end of the 4-wide k loop
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rax, %r14
        movq    %rsi, %r13
        shlq    $3, %r13                # r13 = 8*m : row stride of A
        movq    %rdi, %rbp
        shlq    $3, %rbp                # rbp = 8*n : row stride of C
        movq    %rdi, %rsi              # rsi = rows still to do
        movq    %rcx, 80(%rsp)          # remember base of A
        movq    %rcx, %rbx              # rbx = A row i
        leaq    8(%rdx), %rdi           # rdi = exclusive end of row i's update
        testq   %rsi, %rsi
        jz      .Ldone

# ----------------------------------------------------------------------------
# Row loop (i = 0 .. n-1):
#   rdx = C row i      rbx = A row i      rdi = C[i] + 8*(i+1), exclusive
#   r8  = column cursor in the C row
#   r9/r10/r11/rcx = A rows of the four columns of the current block
# ----------------------------------------------------------------------------
.Lrow:
        movq    %rdx, %r8               # r8 = column cursor at C[i][0]
        movq    %rdi, %rax
        subq    %rdx, %rax              # 8*(i+1)
        shrq    $5, %rax                # number of complete 4-column blocks
        movq    %rax, %r15
        movq    80(%rsp), %r9           # r9 = A row j (first block: j = 0)
        leaq    (%r9,%r13), %r10        # r10 = A row j+1
        leaq    (%r9,%r13,2), %r11      # r11 = A row j+2
        leaq    (%r10,%r13,2), %rcx     # rcx = A row j+3
        testq   %r15, %r15
        jz      .Lremcalc

# --------------------------- four-column block ------------------------------
.Lblk:
        vxorps  %ymm8,  %ymm8,  %ymm8   # per column two independent chains:
        vxorps  %ymm9,  %ymm9,  %ymm9   #   col j+0: ymm8,  ymm9
        vxorps  %ymm10, %ymm10, %ymm10  #   col j+1: ymm10, ymm11
        vxorps  %ymm11, %ymm11, %ymm11  #   col j+2: ymm12, ymm13
        vxorps  %ymm12, %ymm12, %ymm12  #   col j+3: ymm14, ymm15
        vxorps  %ymm13, %ymm13, %ymm13
        vxorps  %ymm14, %ymm14, %ymm14
        vxorps  %ymm15, %ymm15, %ymm15
        xorq    %rax, %rax              # rax = byte offset k
        cmpq    %r12, %rax
        jae     .Lk4
.Lk8:                                   # eight k values per iteration
        vmovupd (%rbx,%rax), %ymm0      # A[i][k+0 .. k+3]
        vmovupd 32(%rbx,%rax), %ymm1    # A[i][k+4 .. k+7]

        vmovupd (%r9,%rax), %ymm2       # A[j+0][k .. k+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd 32(%r9,%rax), %ymm2     # A[j+0][k+4 .. k+7]
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm9, %ymm9

        vmovupd (%r10,%rax), %ymm2      # column j+1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        vmovupd 32(%r10,%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm11, %ymm11

        vmovupd (%r11,%rax), %ymm2      # column j+2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm12, %ymm12
        vmovupd 32(%r11,%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm13, %ymm13

        vmovupd (%rcx,%rax), %ymm2      # column j+3
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm14, %ymm14
        vmovupd 32(%rcx,%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm15, %ymm15

        addq    $64, %rax
        cmpq    %r12, %rax
        jb      .Lk8

.Lk4:                                   # further multiples of four k values
        cmpq    %r14, %rax
        jae     .Ltail
.Lk4l:
        vmovupd (%rbx,%rax), %ymm0
        vmovupd (%r9,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd (%r10,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        vmovupd (%r11,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm12, %ymm12
        vmovupd (%rcx,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm14, %ymm14
        addq    $32, %rax
        cmpq    %r14, %rax
        jb      .Lk4l

.Ltail:                                 # YMM loops are finished here, so the
        vxorps  %xmm0, %xmm0, %xmm0     # low lanes of ymm0..ymm3 are free:
        vxorps  %xmm1, %xmm1, %xmm1     # initialise the four tail sums to
        vxorps  %xmm2, %xmm2, %xmm2     # zero unconditionally (also when
        vxorps  %xmm3, %xmm3, %xmm3     # there are no tail elements at all)
        cmpq    %r13, %rax
        jae     .Lreduce
.Ltaill:
        vmovsd  (%rbx,%rax), %xmm4      # A[i][k]
        vmovsd  (%r9,%rax), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  (%r10,%rax), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  (%r11,%rax), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rcx,%rax), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $8, %rax
        cmpq    %r13, %rax
        jb      .Ltaill

.Lreduce:                               # eight chains -> four dot products
        vaddpd  %ymm9,  %ymm8,  %ymm8   # column j+0: merge both of its chains
        vaddpd  %ymm11, %ymm10, %ymm10  # column j+1
        vaddpd  %ymm13, %ymm12, %ymm12  # column j+2
        vaddpd  %ymm15, %ymm14, %ymm14  # column j+3

        vextractf128 $1, %ymm8, %xmm4   # {s2, s3} of column j+0
        vaddpd  %xmm8, %xmm4, %xmm4     # {s0+s2, s1+s3}
        vhaddpd %xmm4, %xmm4, %xmm4     # both lanes = the full dot product
        vmovsd  %xmm4, 16(%rsp)
        vextractf128 $1, %ymm10, %xmm5  # column j+1
        vaddpd  %xmm10, %xmm5, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5
        vmovsd  %xmm5, 24(%rsp)
        vextractf128 $1, %ymm12, %xmm6  # column j+2
        vaddpd  %xmm12, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vmovsd  %xmm6, 32(%rsp)
        vextractf128 $1, %ymm14, %xmm7  # column j+3
        vaddpd  %xmm14, %xmm7, %xmm7
        vhaddpd %xmm7, %xmm7, %xmm7
        vmovsd  %xmm7, 40(%rsp)

        vmovsd  %xmm0, 48(%rsp)         # tail sums, columns j+0 .. j+3
        vmovsd  %xmm1, 56(%rsp)
        vmovsd  %xmm2, 64(%rsp)
        vmovsd  %xmm3, 72(%rsp)

        vbroadcastsd (%rsp), %ymm4      # alpha
        vbroadcastsd 8(%rsp), %ymm5     # beta
        vmovupd 16(%rsp), %ymm6         # dots:   {d0, d1, d2, d3}
        vmovupd 48(%rsp), %ymm7         # tails:  {t0, t1, t2, t3}
        vaddpd  %ymm7, %ymm6, %ymm6     # dot + tail
        vmulpd  %ymm4, %ymm6, %ymm6     # * alpha
        vmovupd (%r8), %ymm2            # C[i][j .. j+3]
        vmulpd  %ymm5, %ymm2, %ymm2     # * beta
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%r8)            # store back (only j <= i is touched)

        addq    $32, %r8                # next four columns
        leaq    (%r9,%r13,4), %r9       # r9 = next four rows of A
        leaq    (%r9,%r13), %r10
        leaq    (%r9,%r13,2), %r11
        leaq    (%r10,%r13,2), %rcx
        decq    %r15
        jnz     .Lblk

# ---------------------- trailing (i+1) mod 4 columns ------------------------
.Lremcalc:
        movq    %rdi, %rax
        subq    %r8, %rax
        shrq    $3, %rax
        movq    %rax, %r15
        testq   %r15, %r15
        jz      .Lrowend
.Lreml:                                 # one column j; r9 = A row j
        vxorps  %ymm0, %ymm0, %ymm0     # two 8-wide chains
        vxorps  %ymm1, %ymm1, %ymm1
        xorq    %rax, %rax
        cmpq    %r12, %rax
        jae     .Lrd4
.Lrd8:
        vmovupd (%rbx,%rax), %ymm2
        vmovupd (%r9,%rax), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%rbx,%rax), %ymm2
        vmovupd 32(%r9,%rax), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rax
        cmpq    %r12, %rax
        jb      .Lrd8
.Lrd4:
        cmpq    %r14, %rax
        jae     .Lrdt
.Lrd4l:
        vmovupd (%rbx,%rax), %ymm2
        vmovupd (%r9,%rax), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %rax
        cmpq    %r14, %rax
        jb      .Lrd4l
.Lrdt:                                  # YMM loops are finished; ymm2 is dead,
        vxorps  %xmm2, %xmm2, %xmm2     # so the tail accumulator starts at 0
        cmpq    %r13, %rax
        jae     .Lrdone
.Lrdtl:
        vmovsd  (%rbx,%rax), %xmm3      # A[i][k]
        vmovsd  (%r9,%rax), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %rax
        cmpq    %r13, %rax
        jb      .Lrdtl
.Lrdone:                                # horizontal sum, scale, store
        vaddpd  %ymm1, %ymm0, %ymm0     # merge the two 8-wide chains
        vextractf128 $1, %ymm0, %xmm1   # {s2, s3}
        vaddpd  %xmm0, %xmm1, %xmm1     # {s0+s2, s1+s3}
        vhaddpd %xmm1, %xmm1, %xmm1     # both lanes = full dot product
        vaddsd  %xmm2, %xmm1, %xmm1     # + scalar tail
        vmulsd  (%rsp), %xmm1, %xmm1    # * alpha
        vmovsd  (%r8), %xmm3
        vmulsd  8(%rsp), %xmm3, %xmm3   # * beta
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8                 # next column
        addq    %r13, %r9               # next row of A (j+1)
        decq    %r15
        jnz     .Lreml

.Lrowend:
        addq    %rbp, %rdx              # advance to the next row of C
        addq    %r13, %rbx              # advance to the next A row (i+1)
        addq    %rbp, %rdi              # exclusive end: one row further ...
        addq    $8, %rdi                # ... and one column longer
        decq    %rsi
        jnz     .Lrow

.Ldone:
        vzeroupper
        vmovups 312(%rsp), %ymm15
        vmovups 280(%rsp), %ymm14
        vmovups 248(%rsp), %ymm13
        vmovups 216(%rsp), %ymm12
        vmovups 184(%rsp), %ymm11
        vmovups 152(%rsp), %ymm10
        vmovups 120(%rsp), %ymm9
        vmovups 88(%rsp),  %ymm8
        addq    $344, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
