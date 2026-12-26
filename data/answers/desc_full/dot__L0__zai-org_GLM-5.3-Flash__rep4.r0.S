# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
# Uses AVX/AVX2 (256-bit), no AVX-512, no calls.

    .text
    .globl  dot
    .p2align 4
dot:
    # Accumulators:
    #   ymm0 : vector accumulator #1 (4 doubles)
    #   ymm1 : vector accumulator #2 (4 doubles)
    #   xmm2 : scalar accumulator for the tail (n % 4 elements)
    vxorpd      %xmm0, %xmm0, %xmm0
    vxorpd      %xmm1, %xmm1, %xmm1
    vxorpd      %xmm2, %xmm2, %xmm2
    mov         %rdi, %rax                  # rax = remaining element count

.Lloop8:                                    # main loop: 8 doubles per iteration
    cmp         $8, %rax
    jl          .Lloop4
    vmovupd     (%rsi), %ymm3
    vmulpd      (%rdx), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0
    vmovupd     32(%rsi), %ymm3
    vmulpd      32(%rdx), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    add         $64, %rsi
    add         $64, %rdx
    sub         $8, %rax
    jmp         .Lloop8

.Lloop4:                                    # leftover block: 4 doubles
    cmp         $4, %rax
    jl          .Ltail
    vmovupd     (%rsi), %ymm3
    vmulpd      (%rdx), %ymm3, %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0
    add         $32, %rsi
    add         $32, %rdx
    sub         $4, %rax

.Ltail:                                     # leftover elements: 1 at a time
    test        %rax, %rax
    je          .Lreduce
.Lloop1:
    vmovsd      (%rsi), %xmm3
    vmulsd      (%rdx), %xmm3, %xmm3
    vaddsd      %xmm3, %xmm2, %xmm2
    add         $8, %rsi
    add         $8, %rdx
    dec         %rax
    jnz         .Lloop1

.Lreduce:                                   # horizontal reduction of vector sums
    vaddpd      %ymm1, %ymm0, %ymm0         # combine the two vector accumulators
    vextractf128 $1, %ymm0, %xmm3            # high 128-bit lane
    vaddpd      %xmm3, %xmm0, %xmm0         # pairwise add (2 lanes -> 2 sums)
    vhaddpd     %xmm0, %xmm0, %xmm0         # both lanes now hold the total
    vaddsd      %xmm2, %xmm0, %xmm0         # add scalar tail sum
    vzeroupper
    ret
