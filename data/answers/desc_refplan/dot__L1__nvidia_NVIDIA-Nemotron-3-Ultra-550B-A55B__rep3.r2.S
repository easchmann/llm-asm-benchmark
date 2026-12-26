.global dot
.type dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# return in xmm0

.section .text
dot:
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = n & -4  (largest multiple of 4 <= n)
    xorq    %rcx, %rcx         # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # clear vector accumulator

.Lvec_loop:
    cmpq    %rcx, %rax
    jge     .Lvec_done
    vmovupd (%rsi,%rcx,8), %ymm1          # load 4 doubles from x
    vmovupd (%rdx,%rcx,8), %ymm2          # load 4 doubles from y
    vmulpd  %ymm1, %ymm2, %ymm1           # multiply x * y
    vaddpd  %ymm1, %ymm0, %ymm0           # accumulate
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 partial sums) to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low -> two partial sums in xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1 # swap the two doubles
    vaddsd  %xmm1, %xmm0, %xmm0     # add high to low -> total sum in low 64 bits of xmm0

    # Scalar loop for remaining 0..3 elements
.Lscalar_loop:
    cmpq    %rcx, %rdi
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
