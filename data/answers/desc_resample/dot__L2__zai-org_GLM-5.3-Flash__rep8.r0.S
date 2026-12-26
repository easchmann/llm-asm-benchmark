# double dot(long n, const double *x, const double *y)
#
# Computes the dot product sum_i x[i]*y[i] of two double vectors of
# length n (n >= 1).
#
# Strategy:
#   - The bulk of the data is processed with AVX (YMM) 4-wide double
#     vectors, 8 elements per iteration using two independent
#     accumulators for better ILP.
#   - A leftover group of 4 elements is handled with one more YMM op.
#   - The final 0..3 elements are handled with scalar SSE2 math.
#   - AVX unaligned (vmovupd) loads are used, so no alignment
#     assumptions about x and y are made.
#
# GNU assembler, AT&T syntax, x86-64 System V, no external calls.

    .text
    .globl dot
    .type  dot, @function

dot:
    # rdi = n, rsi = x, rdx = y

    movq    %rdi, %r9
    andq    $-4, %r9            # r9 = number of elements handled by vectors
                                #      (largest multiple of 4 <= n)
    movq    %rdi, %r8
    andq    $3, %r8             # r8 = scalar tail element count (n % 4)

    testq   %r9, %r9
    jz      .Lscalar_only

    # ---- vectorized part ----
    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1

    cmpq    $8, %r9
    jb      .Lfour                  # only a single 4-element group

.Lloop8:
    vmovupd (%rsi), %ymm2           # x[i..i+3]
    vmulpd  (%rdx), %ymm2, %ymm2    # x * y
    vaddpd  %ymm2, %ymm0, %ymm0     # acc0 += x*y
    vmovupd 32(%rsi), %ymm3         # x[i+4..i+7]
    vmulpd  32(%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1     # acc1 += x*y
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %r9
    cmpq    $8, %r9
    jae     .Lloop8

    testq   %r9, %r9
    jz      .Lreduce

.Lfour:
    vmovupd (%rsi), %ymm2           # one last group of 4
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

.Lreduce:
    vaddpd        %ymm1, %ymm0, %ymm0    # combine the two accumulators
    vextractf128  $1, %ymm0, %xmm1       # high 128-bit lane
    vaddpd        %xmm1, %xmm0, %xmm0    # two partial sums
    vhaddpd       %xmm0, %xmm0, %xmm0    # low lane = full horizontal sum
    jmp           .Ltail

.Lscalar_only:
    vxorpd  %xmm0, %xmm0, %xmm0     # result accumulator starts at 0

    # ---- scalar tail (0..3 elements, x/y already advanced) ----
.Ltail:
    testq   %r8, %r8
    jz      .Ldone
.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
