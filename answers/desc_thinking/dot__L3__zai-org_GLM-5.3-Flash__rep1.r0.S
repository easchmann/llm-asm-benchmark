# double dot(long n, const double *x, const double *y)
# Computes the dot product of x[0..n-1] and y[0..n-1].
# AT&T syntax, GNU assembler, System V AMD64 ABI.
# n      -> %rdi
# x      -> %rsi
# y      -> %rdx
# result -> %xmm0

    .text
    .globl dot
    .type  dot, @function

dot:
    # 256-bit accumulators for the AVX loop (cleared via integer xor to
    # avoid depending on AVX for zeroing before we start).
    vpxor   %xmm8, %xmm8, %xmm8
    vpxor   %xmm9, %xmm9, %xmm9

    movq    %rdi, %rax                  # rax = remaining element count

.Lloop8:
    # --- main loop: 8 doubles (32 bytes) per iteration, two y accumulators ---
    cmpq    $16, %rax
    jb      .Lloop8_tail
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm8, %ymm8
    vaddpd  %ymm1, %ymm9, %ymm9
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $16, %rax
    jmp     .Lloop8

.Lloop8_tail:
    cmpq    $8, %rax
    jb      .Lloop4_init
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $8, %rax
    jmp     .Lloop8_tail

.Lloop4_init:
    # combine the two ymm accumulators into one xmm accumulator
    vextractf128 $1, %ymm9, %xmm10
    vextractf128 $1, %ymm8, %xmm11
    vaddpd  %xmm10, %xmm9, %xmm9    # xmm9 low/high lanes summed pairs
    vaddpd  %xmm11, %xmm8, %xmm8
    vaddpd  %xmm9, %xmm8, %xmm8     # xmm8 holds 4 pair-products
    vpxor   %xmm9, %xmm9, %xmm9     # xmm9 = xmm accumulator from here on

.Lloop4:
    # --- middle loop: 4 doubles (16 bytes) per iteration ---
    cmpq    $4, %rax
    jb      .Lreduce
    vmovupd (%rsi), %xmm0
    vmovupd (%rdx), %xmm1
    vmulpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm9, %xmm9
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $4, %rax
    jmp     .Lloop4

.Lreduce:
    # add 128-bit accumulator into 256-bit accumulator
    vaddpd  %xmm9, %xmm8, %xmm8
    # horizontal sum of the two 64-bit lanes of xmm8
    vunpckhpd %xmm8, %xmm8, %xmm1   # xmm1 = high lane
    vaddsd  %xmm1, %xmm8, %xmm0     # xmm0 low = total of lane sums
    # seed result with the vertical totals already folded in: after the
    # vaddpd above, each lane of xmm8 contains a1+a0 type partial sums,
    # so their sum is the full vector partial dot product.
    vmovapd %xmm8, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    # combine everything computed so far into xmm0
    vaddsd  %xmm2, %xmm0, %xmm0

.Lloop1:
    # --- tail loop: remaining elements, one at a time ---
    testq   %rax, %rax
    je      .Ldone
    vaddsd  (%rsi), %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rax
    jmp     .Lloop1

.Ldone:
    ret

    .size dot, .-dot
