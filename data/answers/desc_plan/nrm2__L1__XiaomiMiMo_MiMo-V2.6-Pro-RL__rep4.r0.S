        .text

# double nrm2(long n, const double *x)
#
# System V AMD64:   n -> %rdi,  x -> %rsi,  result -> %xmm0
#
# Computes  s = sum_{i=0}^{n-1} x[i]*x[i]  and returns sqrt(s).
# Uses only integer GP registers and SSE2/AVX (VEX) instructions,
# no function calls, no stack usage, no faults past x[n-1].

        .globl  nrm2
        .type   nrm2,@function
        .p2align 4

nrm2:
        movq    %rdi, %rcx              # %rcx = remaining element count
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A (4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B (4 lanes)
        vxorpd  %xmm4, %xmm4, %xmm4     # tail (2 doubles)
        vxorpd  %xmm5, %xmm5, %xmm5     # tail (1 double)

        # ---- main AVX loop: 8 elements per iteration --------------------
        cmpq    $8, %rcx
        jl      .Ltail4

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm2           # x[i .. i+3]
        vmulpd  %ymm2, %ymm2, %ymm2     # squares
        vaddpd  %ymm2, %ymm0, %ymm0     # s += ...

        vmovupd 32(%rsi), %ymm3         # x[i+4 .. i+7]
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $64, %rsi
        subq    $8, %rcx
        cmpq    $8, %rcx
        jge     .Lloop8

        # ---- leftover block of 4 doubles (at most once) -----------------
.Ltail4:
        cmpq    $4, %rcx
        jl      .Ltail2
        vmovupd (%rsi), %ymm3
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $32, %rsi
        subq    $4, %rcx

        # ---- leftover pair of doubles (at most once) --------------------
.Ltail2:
        cmpq    $2, %rcx
        jl      .Ltail1
        vmovupd (%rsi), %xmm3
        vmulpd  %xmm3, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm4, %xmm4
        addq    $16, %rsi
        subq    $2, %rcx

        # ---- leftover single double (at most once) ----------------------
.Ltail1:
        cmpq    $1, %rcx
        jl      .Lreduce
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5

        # ---- horizontal reduction of all accumulators -------------------
.Lreduce:
        vaddpd      %ymm1, %ymm0, %ymm0         # merge A and B
        vextractf128 $1, %ymm0, %xmm6           # high 128 bits
        vaddpd      %xmm6, %xmm0, %xmm0         # 128-bit pairwise sum
        vpermilpd   $1, %xmm0, %xmm6            # swap the two lanes
        vaddsd      %xmm6, %xmm0, %xmm0         # scalar vector sum

        vpermilpd   $1, %xmm4, %xmm6            # swap the two tail lanes
        vaddsd      %xmm6, %xmm4, %xmm4         # tail pair -> scalar
        vaddsd      %xmm4, %xmm0, %xmm0
        vaddsd      %xmm5, %xmm0, %xmm0         # single-element tail

        vsqrtsd     %xmm0, %xmm0, %xmm0         # return sqrt(s)
        ret

        .size   nrm2,.-nrm2

        .section .note.GNU-stack,"",@progbits
