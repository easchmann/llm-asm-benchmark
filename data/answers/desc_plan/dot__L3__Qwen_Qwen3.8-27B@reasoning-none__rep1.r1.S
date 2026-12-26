.text
.globl dot

# double dot(long n, const double *x, const double *y)
# System V ABI: edi=n, rsi=x, rdx=y, return in xmm0

dot:
    cmpq    $4, %rdi
    jb      .Lsmall_n

    # Vector path: process 4 elements at a time
    vzeroupper
    vpxor   %ymm1, %ymm1, %ymm1       # zero ymm1 accumulator

.Lvec_loop:
    vmovupd (%rsi), %ymm2              # load 4 doubles from x
    vmovupd (%rdx), %ymm3              # load 4 doubles from y
    vmulpd  %ymm2, %ymm3, %ymm3        # element-wise multiply
    vaddpd  %ymm3, %ymm1, %ymm1        # accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvec_loop

    # Horizontal sum of ymm1's 4 elements
    vextractf128 $1, %ymm1, %xmm2      # [s2, s3]
    vextractf128 $0, %ymm1, %xmm3      # [s0, s1]
    vaddpd  %xmm2, %xmm3, %xmm3        # [s0+s2, s1+s3]
    vpermilpd $2, %xmm3, %xmm4         # [s1+s3, s0+s2]
    vaddpd  %xmm3, %xmm4, %xmm3        # [total, total]
    vmovsd  %xmm3, (%rsp)              # store total sum to stack
    movsd   (%rsp), %xmm0              # load total sum into xmm0

    vzeroupper
    jmp     .Lscalar

.Lsmall_n:
    vzeroupper
    vxorpd  %xmm0, %xmm0, %xmm0        # zero xmm0

.Lscalar:
    test    %rdi, %rdi
    jbe     .Lret

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    test    %rdi, %rdi
    jnz     .Lscalar_loop

.Lret:
    vzeroupper
    ret
