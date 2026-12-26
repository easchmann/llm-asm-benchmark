        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4

# double nrm2(long n, const double *x)
#   %rdi = n (n >= 1)
#   %rsi = pointer to n doubles (arbitrary alignment)
#   returns sqrt(sum_i x[i]^2) in %xmm0
#
# Register usage (all caller-saved, no callee-saved regs touched):
#   %rdi : n (kept intact for the tail count)
#   %rsi : current pointer into x
#   %rax : scratch counter (block count / tail element count)
#   %ymm0: accumulator A (lanes 0..3)
#   %ymm1: accumulator B (independent chain for elements 4..7 of each block)
#   %ymm2, %ymm3: load/square temporaries
#   %xmm2: scalar tail accumulator, %xmm3: scalar load temp

nrm2:
        # number of full 8-element blocks
        movq    %rdi, %rax
        shrq    $3, %rax

        # zero both vector accumulators
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B

        # main vector loop: 8 doubles per iteration
        testq   %rax, %rax
        jz      .Ltail_setup

.Lvloop:
        vmovupd (%rsi), %ymm2           # x[i+0 .. i+3]
        vmulpd  %ymm2, %ymm2, %ymm2     # squares
        vaddpd  %ymm2, %ymm0, %ymm0     # A += squares            (ymm0 = ymm0 + ymm2)

        vmovupd 32(%rsi), %ymm3         # x[i+4 .. i+7]
        vmulpd  %ymm3, %ymm3, %ymm3     # squares
        vaddpd  %ymm3, %ymm1, %ymm1     # B += squares            (ymm1 = ymm1 + ymm3)

        addq    $64, %rsi               # advance 8 doubles = 64 bytes
        decq    %rax
        jnz     .Lvloop

.Ltail_setup:
        # remaining elements: n & 7
        movq    %rdi, %rax
        andq    $7, %rax

        # separate scalar accumulator for the tail
        vxorpd  %xmm2, %xmm2, %xmm2
        jz      .Lreduce

.Ltloop:
        vmovsd  (%rsi), %xmm3           # load x[i]
        vmulsd  %xmm3, %xmm3, %xmm3     # square                  (xmm3 = x[i]^2)
        vaddsd  %xmm3, %xmm2, %xmm2     # tail += square          (xmm2 = xmm2 + xmm3)
        addq    $8, %rsi
        decq    %rax
        jnz     .Ltloop

.Lreduce:
        # fold accumulator B into A (lane-wise)
        vaddpd  %ymm1, %ymm0, %ymm0     # ymm0 = ymm0 + ymm1

        # add the scalar tail sum (zero if no tail elements)
        vaddsd  %xmm2, %xmm0, %xmm0     # lane0 += tail sum

        # horizontal add of the 4 lanes of ymm0 into xmm0 lane 0
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = {lane2, lane3}
        vaddpd  %xmm1, %xmm0, %xmm0     # lane0 = s0+s2, lane1 = s1+s3
        vpsrldq $8, %xmm0, %xmm1        # xmm1[63:0] = old lane1
        vaddsd  %xmm1, %xmm0, %xmm0     # total sum of squares in xmm0 lane 0

        # final result
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
