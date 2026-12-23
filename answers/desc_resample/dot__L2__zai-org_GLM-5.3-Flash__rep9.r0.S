    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# %rdi = n, %rsi = x, %rdx = y
# Returns sum(x[i] * y[i]) in %xmm0.
#
# Strategy:
#   - main loop: 8 doubles per iteration (two AVX 256-bit accumulators)
#   - tail: one 256-bit block (4 doubles) if 4 or more remain
#   - scalar loop for the remaining 0..3 elements
#   - horizontal reduction of the vector accumulators, plus scalar tail sum

dot:
    # zero vector accumulators and scalar tail accumulator
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %xmm3, %xmm3, %xmm3
    mov     %rdi, %rax              # rax = remaining count

.Lloop8:
    cmp     $8, %rax
    jb      .Ltail4
    vmovupd (%rsi), %ymm0          # x[i..i+3]
    vmovupd 32(%rsi), %ymm1        # x[i+4..i+7]
    vmulpd  (%rdx), %ymm0, %ymm0   # x * y
    vmulpd  32(%rdx), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm8, %ymm8    # accumulate
    vaddpd  %ymm1, %ymm9, %ymm9
    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rax
    jmp     .Lloop8

.Ltail4:
    cmp     $4, %rax
    jb      .Lscalar
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdx), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rax

.Lscalar:
    test    %rax, %rax
    jz      .Lreduce
.Lsloop:
    movsd   (%rsi), %xmm0
    mulsd   (%rdx), %xmm0
    addsd   %xmm0, %xmm3
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lsloop

.Lreduce:
    vaddpd  %ymm9, %ymm8, %ymm0    # combine the two accumulators
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # pairwise add: [a0+a1, a2+a3]
    haddpd  %xmm0, %xmm0           # low lane = total vector sum
    vzeroupper
    vaddsd  %xmm3, %xmm0, %xmm0    # add scalar tail part
    ret

    .size   dot, .-dot
