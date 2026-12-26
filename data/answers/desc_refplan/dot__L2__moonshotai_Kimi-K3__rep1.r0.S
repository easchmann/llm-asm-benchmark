    .text
    .globl  dot
    .type   dot, @function

# double dot(long n /* rdi */, const double *x /* rsi */, const double *y /* rdx */)
# result in xmm0; rcx = index i, rax = n & -4
dot:
    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator = {0,0,0,0}
    xorl    %ecx, %ecx               # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax                # rax = n & ~3 (vector-loop bound)

    cmpq    %rax, %rcx
    jge     .Lreduce                 # skip if fewer than 4 elements

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1     # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate into four lanes
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1    # fold upper 128 bits onto lower
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1    # fold upper lane onto low lane
    vaddsd  %xmm1, %xmm0, %xmm0      # scalar sum now in xmm0

.Lscalar:
    cmpq    %rdi, %rcx
    jge     .Ldone                   # done when i >= n
    vmovsd  (%rsi,%rcx,8), %xmm1     # x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1   # x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0      # add to sum
    addq    $1, %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper                       # clear upper state, keeps xmm0
    ret

    .size   dot, .-dot
