# dot product: double dot(long n, const double *x, const double *y)
# System V AMD64 calling convention
.globl dot
.text
dot:
    # rdi = n, rsi = x, rdx = y
    xorps %xmm0, %xmm0          # scalar sum = 0.0
    xor %ecx, %ecx              # index i = 0

    # If fewer than 4 elements, skip vector loop
    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorised loop: process 4 doubles per iteration
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator vector = 0.0
.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm2  # load y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm1    # x*y
    vaddpd %ymm1, %ymm0, %ymm0    # acc += product
    add $4, %rcx
    sub $4, %rdi                  # remaining count
    cmp $4, %rdi
    jge .Lvec_loop

    # Horizontally sum the four lanes of ymm0 into xmm0
    vextractf128 $0, %ymm0, %xmm0 # low lane
    vextractf128 $1, %ymm0, %xmm1 # high lane
    vaddpd %xmm1, %xmm0, %xmm0    # add lanes
    vhaddpd %xmm0, %xmm0, %xmm0   # sum of the two remaining values

    test %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    # Scalar loop for leftovers (or entire loop if n < 4)
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rcx
    dec %rdi
    jg .Lscalar_loop

.Ldone:
    vzeroupper                    # clear AVX state
    ret
