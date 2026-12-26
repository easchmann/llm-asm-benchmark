    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# System V: n -> rdi, x -> rsi, y -> rdx, return in xmm0
dot:
    # zero the 4-lane accumulator
    vxorpd      %ymm0, %ymm0, %ymm0

    # rax = n & -4  (largest multiple of 4 not exceeding n)
    movq        %rdi, %rax
    andq        $-4, %rax

    # rcx = element index i, starting at 0
    xorl        %ecx, %ecx

    # vector loop: while i < rax, process 4 doubles per iteration
    cmpq        %rax, %rcx
    jnl         .Lreduce
.Lvec_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1        # x[i..i+3] (unaligned ok)
    vmulpd      (%rdx,%rcx,8), %ymm1, %ymm1 # * y[i..i+3]
    vaddpd      %ymm1, %ymm0, %ymm0         # accumulate into 4 lanes
    addq        $4, %rcx
    cmpq        %rax, %rcx
    jl          .Lvec_loop

    # reduce the 4 partial lanes to a scalar in xmm0 low lane
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1           # upper two lanes
    vaddpd      %xmm1, %xmm0, %xmm0         # [a0+a2, a1+a3]
    movhlps     %xmm0, %xmm1                # xmm1 = a1+a3
    vaddsd      %xmm1, %xmm0, %xmm0         # total sum in xmm0 low lane

    # scalar loop for the remaining n mod 4 elements
.Lscalar_loop:
    cmpq        %rdi, %rcx
    jnl         .Ldone
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    incq        %rcx
    jmp         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
