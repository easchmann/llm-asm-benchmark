    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Check if n >= 8 for vector path
    cmp $8, %rdi
    jl .Lscalar_only

    # Vector path: process n/8 full vectors of 8 doubles
    mov %rdi, %rcx
    shr $3, %rcx          # rcx = n >> 3 (number of full vectors)
    mov %rdi, %rdx
    and $7, %rdx          # rdx = n % 8 (remainder)

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $64, %rsi
    dec %rcx
    jnz .Lvector_loop

    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $0x01, %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $0x02, %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Handle remainder if any
    test %rdx, %rdx
    jz .Ldone_remainder

.Lscalar_tail:
    # Scalar loop for remaining rdx elements
    mov %rdx, %rcx
.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    dec %rcx
    jnz .Lscalar_loop

.Ldone_remainder:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.Lscalar_only:
    # n < 8: scalar path only
    vxorpd %xmm0, %xmm0, %xmm0
    mov %rdi, %rcx
.Lscalar_only_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    dec %rcx
    jnz .Lscalar_only_loop
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
