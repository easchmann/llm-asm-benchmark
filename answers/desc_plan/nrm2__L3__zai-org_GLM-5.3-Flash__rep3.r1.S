# double nrm2(long n, const double *x)
# GNU assembler (AT&T syntax), System V x86-64 Linux
# AVX2/FMA, no AVX-512. n in %rdi, x in %rsi, result in %xmm0.

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # zero the four vector accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # ---- Phase A: main vector loop, 16 doubles per iteration ----
.Lmain_loop:
    cmp     $16, %rdi
    jb      .Lprep_tail

    vmovupd (%rsi), %ymm5           # x[i+0..3]
    vmovupd 32(%rsi), %ymm6         # x[i+4..7]
    vmovupd 64(%rsi), %ymm7         # x[i+8..11]
    vmovupd 96(%rsi), %ymm8         # x[i+12..15]

    vfmadd231pd %ymm5, %ymm5, %ymm0 # acc0 += x*x
    vfmadd231pd %ymm6, %ymm6, %ymm1
    vfmadd231pd %ymm7, %ymm7, %ymm2
    vfmadd231pd %ymm8, %ymm8, %ymm3

    add     $128, %rsi
    sub     $16, %rdi
    jmp     .Lmain_loop

    # ---- Phase B: scalar tail (n mod 16 elements) ----
.Lprep_tail:
    vpxor   %xmm4, %xmm4, %xmm4     # scalar tail accumulator
    test    %rdi, %rdi
    jz      .Lreduce
.Ltail_loop:
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    add     $8, %rsi
    dec     %rdi
    jnz     .Ltail_loop

    # ---- Phase C: horizontal reduction ----
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 = four 4-wide partial sums

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # 2-lane sum in xmm0

    vpermilpd $1, %xmm0, %xmm1      # move high lane to low
    addsd   %xmm1, %xmm0            # full sum of the vector part

    addsd   %xmm4, %xmm0            # fold in the scalar tail
    sqrtsd  %xmm0, %xmm0            # result = sqrt(sum of squares)

    vzeroupper
    ret
.Lend:
    .size nrm2, .Lend - nrm2
