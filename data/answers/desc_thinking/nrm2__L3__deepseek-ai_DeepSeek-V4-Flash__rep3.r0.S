    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    xorps %xmm0, %xmm0          # sum = 0.0
    xor %eax, %eax              # i = 0

    # Handle 4 elements at a time with AVX2 if possible
    mov %rdi, %rcx
    shr $2, %rcx                # count4 = n / 4
    test %rcx, %rcx
    jz .Lloop_scalar            # if n < 4, skip vector loop

    vzeroupper
    vxorps %ymm1, %ymm1, %ymm1  # ymm1 = 0.0 (4 doubles)
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm0 # load 4 doubles
    vmulpd %ymm0, %ymm0, %ymm0  # square
    vaddpd %ymm1, %ymm0, %ymm1  # accumulate
    add $4, %rax
    dec %rcx
    jnz .Lloop4

    # Horizontal sum of ymm1 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm1, %xmm2 # high 2 doubles
    vaddpd %xmm1, %xmm2, %xmm0   # low+high
    vhaddpd %xmm0, %xmm0, %xmm0  # horizontal add of 2 doubles
    # Now xmm0[0] = sum of all 4 values
    vzeroupper

.Lloop_scalar:
    # Handle remaining elements (n % 4) scalar
    mov %rdi, %rcx
    and $3, %ecx                 # rem = n % 4
    test %rcx, %rcx
    jz .Ldone
.Lloop_rem:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    dec %rcx
    jnz .Lloop_rem

.Ldone:
    # xmm0 contains the sum of squares
    sqrtsd %xmm0, %xmm0          # sqrt(sum)
    ret
.size nrm2, .-nrm2
