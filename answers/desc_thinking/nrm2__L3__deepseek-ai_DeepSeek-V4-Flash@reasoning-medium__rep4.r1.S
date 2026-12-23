.text
.globl nrm2
nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator for 4-wide chunks (YMM=4 doubles)
    vxorpd %xmm3, %xmm3, %xmm3      # scalar accumulator for remainder

    mov %rsi, %rcx                  # copy pointer to rcx

    # main loop: process 4 doubles at a time
    cmp $4, %rdi
    jl .Lscalar
.Lloop4:
    vmovupd (%rcx), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rcx                   # 4 doubles = 32 bytes
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lloop4

.Lscalar:
    # handle remaining 0..3 elements scalar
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
    # horizontally add the 4 lane sums in ymm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 2 doubles of ymm0
    vaddpd %xmm1, %xmm0, %xmm0      # now xmm0 has 2 partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # reduce to 1 partial sum
    vhaddpd %xmm0, %xmm0, %xmm0     # total sum in low 64 bits

    # add scalar remainder sum
    vaddsd %xmm3, %xmm0, %xmm0

    # compute square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

