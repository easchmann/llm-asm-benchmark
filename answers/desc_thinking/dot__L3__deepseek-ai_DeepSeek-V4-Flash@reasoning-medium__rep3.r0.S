.text
.globl dot
# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    vxorpd %ymm0, %ymm0, %ymm0        # accumulator ymm0 = 0

    # vector count = n / 4
    movq %rdi, %rcx
    shrq $2, %rcx
    jz .Lremainder

.Lvector:
    vmovupd (%rsi), %ymm1             # load 4 doubles from x
    vmovupd (%rdx), %ymm2             # load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm3        # multiply
    vaddpd %ymm3, %ymm0, %ymm0        # accumulate
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector

.Lremainder:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0        # combine the two double lanes
    vhaddpd %xmm0, %xmm0, %xmm0       # final sum in low quad

    # remainder = n % 4
    movq %rdi, %rax
    andq $3, %rax
    jz .Ldone

.Lscalar:
    vmovsd (%rsi), %xmm1              # load double from x
    vmovsd (%rdx), %xmm2              # load double from y
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # add to result
    addq $8, %rsi
    addq $8, %rdx
    decq %rax
    jnz .Lscalar

.Ldone:
    ret
