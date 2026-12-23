# ============================================================================
#  void syrk(long n, long m, double alpha, double beta,
#            double *C, const double *A)
#
#  C = beta*C + alpha*A*A^T  on the lower triangle of C (j <= i, diagonal
#  included); entries with j > i are left completely untouched.
#  Row-major layout: element (i,j) of a matrix with c columns is at i*c + j.
#  n >= 1, m >= 1 are runtime values.  C and A do not overlap.
#
#  Method:
#   * For each row i of C, the columns 0..i are processed four at a time.
#     For a block of four columns the four dot products
#         dot( A row i , A row j..j+3 ) = sum_k A[i][k]*A[j][k]
#     are accumulated simultaneously, each with two independent 4-wide YMM
#     chains (k unrolled by 8), sharing the loads of A's row i.  The loads
#     of A[i] and of the four A rows are fully vectorised and contiguous.
#   * k remainders (m mod 8, m mod 4) go through a 4-wide loop and a scalar
#     loop (masked-off lanes stay zero, so nothing out of bounds is read).
#   * The eight accumulators are reduced to four scalars, combined as
#     alpha*dot + beta*C_old and written back with one 4-wide unaligned
#     load/store on the C row.
#   * The trailing (i+1) mod 4 columns are handled one at a time with a dot
#     product that is itself vectorised over k.
#
#  GNU assembler, AT&T syntax, x86-64 System V, Linux.
#  Uses only SSE2/AVX/AVX2-class instructions (no FMA, no AVX-512).
#  No calls.  Position independent (no absolute addressing).
#
#  call-id: 878871
# ============================================================================

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function

# rsp-relative frame (after prologue):
#   (%rsp)      alpha
#   8(%rsp)     beta
#   16(%rsp)    the four dot products of the current 4-column block
#   48(%rsp)    the four scalar tail sums of the block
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

# ---------------------- byte constants and loop bounds ---------------------
        movq    %rsi, %rax              # 8*(m & ~7): end of main 8-wide k loop
        andq    $-8, %rax
        shlq    $3, %rax
        movq    %rax, %r12
        movq    %rsi, %rax              # 8*(m & ~3): end of 4-wide k loop
        andq    $-4, %rax
        shlq    $3, %rax
        movq    %rax, %r14
        movq    %rsi, %r13
        shlq    $3, %r13                # r13 = 8*m : row stride of A
        movq    %rdi, %rbp
        shlq    $3, %rbp                # rbp = 8*n : row stride of C
        movq    %rdi, %rsi              # rsi = rows to do
        movq    %rcx, 80(%rsp)          # keep base of A
        movq    %rcx, %rbx              # rbx = A row i
        leaq    8(%rdx), %rdi           # rdi = exclusive end of update, row 0
        testq   %rsi, %rsi              # rdx = current row of C
        jz      .Ldone

# ----------------------------------------------------------------------------
# Row loop (i = 0 .. n-1):
#   rdx = C row i        rbx = A row i      rdi = C[i] + 8*(i+1), exclusive
#   r8  = cursor into the C row          r9/r10/r11/rcx = four A rows
# ----------------------------------------------------------------------------
.Lrow:
        movq    %rdx, %r8               # r8 = column cursor in the C row
        movq    %rdi, %rax
        subq    %rdx, %rax              # 8*(i+1)
        shrq    $5, %rax                # number of complete 4-column blocks
        movq    %rax, %r15
        movq    80(%rsp), %r9           # r9  = A row j+0 (j = block start)
        leaq    (%r9,%r13), %r10        # r10 = A row j+1
        leaq    (%r9,%r13,2), %r11      # r11 = A row j+2
        leaq    (%r10,%r13,2), %rcx     # rcx = A row j+3
        testq   %r15, %r15
        jz      .Lremcalc

# --------------------------- four-column block ------------------------------
.Lblk:
        vxorps  %ymm8,  %ymm8,  %ymm8   # two chained accumulators per column
        vxorps  %ymm9,  %ymm9,  %ymm9
        vxorps  %ymm10, %ymm10, %ymm10
        vxorps  %ymm11, %ymm11, %ymm11
        vxorps  %ymm12, %ymm12, %ymm12
        vxorps  %ymm13, %ymm13, %ymm13
        vxorps  %ymm14, %ymm14, %ymm14
        vxorps  %ymm15, %ymm15, %ymm15
        xorq    %rax, %rax              # rax = byte offset inside the rows
        cmpq    %r12, %rax
        jae     .Lk4
.Lk8:                                   # eight k values per iteration
        vmovupd (%rbx,%rax), %ymm0      # A[i][k+0 .. k+3]
        vmovupd 32(%rbx,%rax), %ymm1     # A[i][k+4 .. k+7]

        vmovupd (%r9,%rax), %ymm2       # column j+0
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd 32(%r9,%rax), %ymm2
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
        jae     .Lkt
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

.Lkt:                                   # last m%4 k values, scalar
        cmpq    %r13, %rax
        jae     .Lreduce
        vxorps  %xmm0, %xmm0, %xmm0
        vxorps  %xmm1, %xmm1, %xmm1
        vxorps  %xmm2, %xmm2, %xmm2
        vxorps  %xmm3, %xmm3, %xmm3
.Lktl:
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
        jb      .Lktl

.Lreduce:                               # 8 accumulators -> 4 dot products
        vhaddpd %ymm9, %ymm8, %ymm4     # combine the two chains elementwise
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm4, %xmm5, %xmm5     # (dot j+0, dot j+1)
        vmovupd %xmm5, 16(%rsp)
        vhaddpd %ymm13, %ymm12, %ymm6
        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm6, %xmm7, %xmm7     # (dot j+2, dot j+3)
        vmovupd %xmm7, 32(%rsp)

        vmovsd  %xmm0, 48(%rsp)         # scalar tail sums
        vmovsd  %xmm1, 56(%rsp)
        vmovsd  %xmm2, 64(%rsp)
        vmovsd  %xmm3, 72(%rsp)

        vbroadcastsd (%rsp), %ymm4      # alpha
        vbroadcastsd 8(%rsp), %ymm5     # beta
        vmovupd 16(%rsp), %ymm6         # dots
        vmovupd 48(%rsp), %ymm7         # tails
        vaddpd  %ymm7, %ymm6, %ymm6     # dot = partial + tail
        vmulpd  %ymm4, %ymm6, %ymm6     # alpha * dot
        vmovupd (%r8), %ymm2            # C[i][j .. j+3]
        vmulpd  %ymm5, %ymm2, %ymm2     # beta * C
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd %ymm6, (%r8)            # store back (only j <= i is touched)

        addq    $32, %r8                # next four columns
        leaq    (%r9,%r13,4), %r9       # next four rows of A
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
.Lreml:                                 # one column j, r9 = A row j
        vxorps  %ymm0, %ymm0, %ymm0
        vxorps  %ymm1, %ymm1, %ymm1
        vxorps  %xmm2, %xmm2, %xmm2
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
.Lrdt:
        cmpq    %r13, %rax
        jae     .Lrdone
.Lrdtl:
        vmovsd  (%rbx,%rax), %xmm3
        vmovsd  (%r9,%rax), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %rax
        cmpq    %r13, %rax
        jb      .Lrdtl
.Lrdone:                                # reduce, scale and store
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1     # + scalar tail
        vmulsd  (%rsp), %xmm1, %xmm1    # * alpha
        vmovsd  (%r8), %xmm3
        vmulsd  8(%rsp), %xmm3, %xmm3   # * beta
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8                 # next column
        addq    %r13, %r9               # next row of A
        decq    %r15
        jnz     .Lreml

.Lrowend:
        addq    %rbp, %rdx              # advance to the next row of C
        addq    %r13, %rbx              # advance A row i
        addq    %rbp, %rdi              # end of update: one row further ...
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
