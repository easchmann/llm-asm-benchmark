# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, System V x86-64
# Uses AVX (no AVX-512, no FMA -- squares via vmulpd + vaddpd).

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # zero the four vector accumulators
    vpxor   ymm0, ymm0, ymm0
    vpxor   ymm1, ymm1, ymm1
    vpxor   ymm2, ymm2, ymm2
    vpxor   ymm3, ymm3, ymm3

    # ---- Phase A: main vector loop, 16 doubles per iteration ----
.Lmain_loop:
    cmp     rdi, 16
    jb      .Lprep_tail

    vmovupd ymm5, [rsi]            # x[i+0..3]
    vmovupd ymm6, [rsi+32]         # x[i+4..7]
    vmovupd ymm7, [rsi+64]         # x[i+8..11]
    vmovupd ymm8, [rsi+96]         # x[i+12..15]

    vmulpd  ymm5, ymm5, ymm5
    vmulpd  ymm6, ymm6, ymm6
    vmulpd  ymm7, ymm7, ymm7
    vmulpd  ymm8, ymm8, ymm8

    vaddpd  ymm0, ymm0, ymm5
    vaddpd  ymm1, ymm1, ymm6
    vaddpd  ymm2, ymm2, ymm7
    vaddpd  ymm3, ymm3, ymm8

    add     rsi, 128
    sub     rdi, 16
    jmp     .Lmain_loop

    # ---- Phase B: scalar tail (n mod 16 elements) ----
.Lprep_tail:
    vpxor   xmm4, xmm4, xmm4       # scalar tail accumulator
    test    rdi, rdi
    jz      .Lreduce
.Ltail_loop:
    movsd   xmm5, [rsi]
    mulsd   xmm5, xmm5
    addsd   xmm4, xmm5
    add     rsi, 8
    dec     rdi
    jnz     .Ltail_loop

    # ---- Phase C: horizontal reduction ----
.Lreduce:
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2       # ymm0 = four 4-wide partial sums

    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1       # 2-lane sum in xmm0

    vpermilpd xmm1, xmm0, 1        # move high lane to low
    addsd   xmm0, xmm1             # full sum of the vector part

    addsd   xmm0, xmm4             # fold in the scalar tail
    sqrtsd  xmm0, xmm0             # result = sqrt(sum of squares)

    vzeroupper
    ret
.Lend:
    .size nrm2, .Lend - nrm2
