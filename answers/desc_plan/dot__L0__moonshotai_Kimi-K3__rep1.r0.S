    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n (>= 1)
#   rsi = x
#   rdx = y
#   returns sum in xmm0
dot:
    movq    %rdi, %rcx              # rcx = element countdown

    vxorpd  %ymm0, %ymm0, %ymm0     # four independent partial-sum accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

# ---- Phase 1: main loop, 16 doubles (4 x 256-bit blocks) per iteration ----
    cmpq    $16, %rcx
    jl      .Lvec_cleanup

.Lmain_loop:
    vmovupd 0(%rsi), %ymm4          # block 0 -> ymm0
    vmovupd 0(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4         # block 1 -> ymm1
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4         # block 2 -> ymm2
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4         # block 3 -> ymm3
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    cmpq    $16, %rcx
    jge     .Lmain_loop             # exits with rcx in [0, 15]

# ---- Phase 2: vector cleanup, 4 doubles per iteration ----
.Lvec_cleanup:
    cmpq    $4, %rcx
    jl      .Lreduce

.Lvec4_loop:
    vmovupd 0(%rsi), %ymm4
    vmovupd 0(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0     # all cleanup traffic goes into ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvec4_loop             # exits with rcx in [0, 3]

# ---- Phase 3: horizontal reduction of ymm0..ymm3 -> xmm0 ----
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0     # ymm0 += ymm1
    vaddpd  %ymm3, %ymm2, %ymm2     # ymm2 += ymm3
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 += ymm2  (4 lane sums)

    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = two partial doubles
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 low = high double of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 low = total of vector work

    vzeroupper                      # avoid AVX->SSE transition penalty

# ---- Phase 4: scalar tail, 0..3 elements ----
    testq   %rcx, %rcx
    jle     .Ldone

.Lscalar_loop:
    vmovsd  0(%rsi), %xmm1
    vmulsd  0(%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Lscalar_loop

.Ldone:
    ret                             # result already in xmm0

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
