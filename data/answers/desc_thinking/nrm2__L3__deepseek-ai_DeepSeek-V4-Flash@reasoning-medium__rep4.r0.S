.text
.globl nrm2
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator for 8-wide chunks
    vxorpd %xmm3, %xmm3, %xmm3      # scalar accumulator for remainder
    mov %rsi, %rcx

    # main loop: process 8 doubles at a time
    cmp $8, %rdi
    jl .Lscalar
.Lloop8:
    vmovupd (%rcx), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $64, %rcx
    sub $8, %rdi
    cmp $8, %rdi
    jge .Lloop8

.Lscalar:
    # handle remaining 0..7 elements scalar
    test %rdi, %rdi
    jz .Lreduce
.Lscalar_loop:
    vmovsd (%rcx), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    add $8, %rcx
    dec %rdi
    jnz .Lscalar_loop

.Lreduce:
    # horizontally add the 8 lane sums in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # now 4 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # reduce to 2 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # total sum in low 64 bits

    # add scalar remainder sum
    vaddsd %xmm3, %xmm0, %xmm0

    # compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret
