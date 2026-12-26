# ============================================================================
# atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
#   tmp[i] = sum_{j=0..n-1} A[i*n + j] * x[j]        (i = 0 .. m-1)
#   y[j]   = sum_{i=0..m-1} A[i*n + j] * tmp[i]      (j = 0 .. n-1)
#
# System V AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Strategy
#   Phase 1: one row of A at a time -> dot product with x -> tmp[i]
#            inner loop vectorised over the columns of the row (AVX).
#   Phase 2: column blocks of 8 (then 4, then scalar) of A processed
#            by walking down the rows (stride n*8) and accumulating into
#            4 disjoint partial accumulators, which are added at the end.
#            y is written completely before it is read, so no
#            initialisation of y is needed.
#
# Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
# ============================================================================

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # keep the argument registers as they are:
        #   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        movq    %rsi, %rax
        shlq    $3, %rax            # rax = row stride in bytes = n*8
        movq    %rdx, %r15          # r15 = pointer to current row of A
        movq    %r9,  %r12          # r12 = tmp writer
        movq    %rdi, %r13          # r13 = row counter (m)

        # ----------------------------------------------------------------
        # Phase 1 :  tmp[i] = A[i,0:n] . x
        # ----------------------------------------------------------------
        .p2align 4
.Lrow:
        movq    %rsi, %rbx          # rbx = elements left in the row (n)
        movq    %r15, %r10          # r10 = A walker
        movq    %rcx, %r11          # r11 = x walker

        vpxor   %ymm4,  %ymm4,  %ymm4
        vpxor   %ymm5,  %ymm5,  %ymm5
        vpxor   %ymm6,  %ymm6,  %ymm6
        vpxor   %ymm7,  %ymm7,  %ymm7
        vpxor   %ymm15, %ymm15, %ymm15      # scalar tail accumulator

        cmpq    $16, %rbx
        jb      .Lrow4

        .p2align 4
.Lrow16:                                # 4 x 4 doubles, 4 accumulators
        vmovupd (%r10),           %ymm0
        vmovupd 32(%r10),         %ymm1
        vmovupd 64(%r10),         %ymm2
        vmovupd 96(%r10),         %ymm3
        vmulpd  (%r11),           %ymm0, %ymm0
        vmulpd  32(%r11),         %ymm1, %ymm1
        vmulpd  64(%r11),         %ymm2, %ymm2
        vmulpd  96(%r11),         %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        addq    $128, %r10
        addq    $128, %r11
        subq    $16,  %rbx
        cmpq    $16,  %rbx
        jae     .Lrow16

.Lrow4:                                 # 4 doubles at a time
        cmpq    $4, %rbx
        jb      .Lrow1
        .p2align 4
.Lrow4loop:
        vmovupd (%r10),  %ymm0
        vmulpd  (%r11),  %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %r10
        addq    $32, %r11
        subq    $4,  %rbx
        cmpq    $4,  %rbx
        jae     .Lrow4loop

.Lrow1:                                 # scalar tail (0..3 elements)
        testq   %rbx, %rbx
        jz      .Lrowsum
.Lrow1loop:
        vmovsd  (%r10),  %xmm0
        vmulsd  (%r11),  %xmm0, %xmm0
        vaddsd  %xmm0, %xmm15, %xmm15
        addq    $8, %r10
        addq    $8, %r11
        decq    %rbx
        jnz     .Lrow1loop

.Lrowsum:                               # reduce the accumulators to one scalar
        vextractf128 $1, %ymm4, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vextractf128 $1, %ymm5, %xmm1
        vaddpd  %xmm5, %xmm1, %xmm1
        vextractf128 $1, %ymm6, %xmm2
        vaddpd  %xmm6, %xmm2, %xmm2
        vextractf128 $1, %ymm7, %xmm3
        vaddpd  %xmm7, %xmm3, %xmm3
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)           # tmp[i] = dot
        addq    $8,  %r12
        addq    %rax, %r15              # next row
        decq    %r13
        jnz     .Lrow

        # ----------------------------------------------------------------
        # Phase 2 :  y[j] = A[:,j] . tmp     (column blocks of 8 / 4 / 1)
        # ----------------------------------------------------------------
        movq    %rsi, %r14              # r14 = columns left
        movq    %rdx, %r12              # r12 = base pointer of column block

        # --------------- 8 columns per pass -----------------------------
        .p2align 4
.Lcol8:
        cmpq    $8, %r14
        jb      .Lcol4

        movq    %rdi, %rbx              # rows left
        movq    %r12, %r15              # A row walker
        movq    %r9,  %r11              # tmp walker
        vpxor   %ymm4,  %ymm4,  %ymm4   # block 0, rows = 0 mod 4
        vpxor   %ymm5,  %ymm5,  %ymm5   # block 0, rows = 1 mod 4
        vpxor   %ymm6,  %ymm6,  %ymm6   # block 0, rows = 2 mod 4
        vpxor   %ymm7,  %ymm7,  %ymm7   # block 0, rows = 3 mod 4
        vpxor   %ymm8,  %ymm8,  %ymm8   # block 1, rows = 0 mod 4
        vpxor   %ymm9,  %ymm9,  %ymm9   # block 1, rows = 1 mod 4
        vpxor   %ymm10, %ymm10, %ymm10  # block 1, rows = 2 mod 4
        vpxor   %ymm11, %ymm11, %ymm11  # block 1, rows = 3 mod 4

        cmpq    $4, %rbx
        jb      .Lcol8tail
        leaq    (%r15,%rax,2), %r10     # r10 = row i+2
        .p2align 4
.Lcol8rows:
        # row i
        vmovupd     (%r15),         %ymm0
        vmovupd     32(%r15),       %ymm1
        vbroadcastsd (%r11),        %ymm2
        vmulpd      %ymm2, %ymm0, %ymm0
        vmulpd      %ymm2, %ymm1, %ymm1
        vaddpd      %ymm0, %ymm4,  %ymm4
        vaddpd      %ymm1, %ymm8,  %ymm8
        # row i+1
        vmovupd     (%r15,%rax,1),    %ymm0
        vmovupd     32(%r15,%rax,1),  %ymm1
        vbroadcastsd 8(%r11),        %ymm2
        vmulpd      %ymm2, %ymm0, %ymm0
        vmulpd      %ymm2, %ymm1, %ymm1
        vaddpd      %ymm0, %ymm5,  %ymm5
        vaddpd      %ymm1, %ymm9,  %ymm9
        # row i+2
        vmovupd     (%r10),         %ymm0
        vmovupd     32(%r10),       %ymm1
        vbroadcastsd 16(%r11),      %ymm2
        vmulpd      %ymm2, %ymm0, %ymm0
        vmulpd      %ymm2, %ymm1, %ymm1
        vaddpd      %ymm0, %ymm6,  %ymm6
        vaddpd      %ymm1, %ymm10, %ymm10
        # row i+3
        vmovupd     (%r10,%rax,1),    %ymm0
        vmovupd     32(%r10,%rax,1),  %ymm1
        vbroadcastsd 24(%r11),        %ymm2
        vmulpd      %ymm2, %ymm0, %ymm0
        vmulpd      %ymm2, %ymm1, %ymm1
        vaddpd      %ymm0, %ymm7,  %ymm7
        vaddpd      %ymm1, %ymm11, %ymm11

        leaq    (%r15,%rax,4), %r15
        leaq    (%r10,%rax,4), %r10
        addq    $32, %r11
        subq    $4,  %rbx
        cmpq    $4,  %rbx
        jae     .Lcol8rows

.Lcol8tail:                             # 1..3 rows left
        testq   %rbx, %rbx
        jz      .Lcol8sum
.Lcol8one:
        vmovupd     (%r15),      %ymm0
        vmovupd     32(%r15),    %ymm1
        vbroadcastsd (%r11),     %ymm2
        vmulpd      %ymm2, %ymm0, %ymm0
        vmulpd      %ymm2, %ymm1, %ymm1
        vaddpd      %ymm0, %ymm4, %ymm4
        vaddpd      %ymm1, %ymm8, %ymm8
        addq    %rax, %r15
        addq    $8,   %r11
        decq    %rbx
        jnz     .Lcol8one

.Lcol8sum:
        vaddpd  %ymm5,  %ymm4, %ymm4
        vaddpd  %ymm6,  %ymm4, %ymm4
        vaddpd  %ymm7,  %ymm4, %ymm4
        vaddpd  %ymm9,  %ymm8, %ymm8
        vaddpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm11, %ymm8, %ymm8
        vmovupd %ymm4, (%r8)            # y[j .. j+3]
        vmovupd %ymm8, 32(%r8)          # y[j+4 .. j+7]
        addq    $64, %r8
        addq    $64, %r12
        subq    $8,  %r14
        cmpq    $8,  %r14
        jae     .Lcol8

        # --------------- 4 columns per pass -----------------------------
        .p2align 4
.Lcol4:
        cmpq    $4, %r14
        jb      .Lcolsc

        movq    %rdi, %rbx
        movq    %r12, %r15
        movq    %r9,  %r11
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7

        cmpq    $4, %rbx
        jb      .Lcol4tail
        leaq    (%r15,%rax,2), %r10     # row i+2
        .p2align 4
.Lcol4rows:
        vmovupd      (%r15),           %ymm0
        vbroadcastsd (%r11),           %ymm1
        vmulpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm0, %ymm4, %ymm4

        vmovupd      (%r15,%rax,1),    %ymm0
        vbroadcastsd 8(%r11),          %ymm1
        vmulpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm0, %ymm5, %ymm5

        vmovupd      (%r10),           %ymm0
        vbroadcastsd 16(%r11),         %ymm1
        vmulpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm0, %ymm6, %ymm6

        vmovupd      (%r10,%rax,1),    %ymm0
        vbroadcastsd 24(%r11),         %ymm1
        vmulpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm0, %ymm7, %ymm7

        leaq    (%r15,%rax,4), %r15
        leaq    (%r10,%rax,4), %r10
        addq    $32, %r11
        subq    $4,  %rbx
        cmpq    $4,  %rbx
        jae     .Lcol4rows

.Lcol4tail:
        testq   %rbx, %rbx
        jz      .Lcol4sum
.Lcol4one:
        vmovupd      (%r15),  %ymm0
        vbroadcastsd (%r11),  %ymm1
        vmulpd       %ymm1, %ymm0, %ymm0
        vaddpd       %ymm0, %ymm4, %ymm4
        addq    %rax, %r15
        addq    $8,   %r11
        decq    %rbx
        jnz     .Lcol4one

.Lcol4sum:
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm4, %ymm4
        vmovupd %ymm4, (%r8)
        addq    $32, %r8
        addq    $32, %r12
        subq    $4,  %r14               # at most 3 columns left now

        # --------------- 1..3 scalar columns ---------------------------
.Lcolsc:
        testq   %r14, %r14
        jz      .Ldone
        .p2align 4
.Lcolsc_col:
        movq    %rdi, %rbx              # rows
        movq    %r12, %r15              # A column walker
        movq    %r9,  %r11              # tmp walker
        vpxor   %ymm0, %ymm0, %ymm0
.Lcolsc_rows:
        vmovsd  (%r15), %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %rax, %r15
        addq    $8,   %r11
        decq    %rbx
        jnz     .Lcolsc_rows
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r12
        decq    %r14
        jnz     .Lcolsc_col

        # ----------------------------------------------------------------
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
