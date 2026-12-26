    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    cmp $8, %rdi
    jl .Lscalar_only

    # Vector path
    mov %rdi, %rcx
    shr $3, %rcx          # rcx = n / 8
    mov %rdi, %rdx
    and $7, %rdx          # rdx = n % 8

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
    # Now xmm0 has 4 doubles [a0,a1,a2,a3]
    # Reduce to 2 doubles
    vmovapd %xmm0, %xmm1
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [a2,a3]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a0+a2, a1+a3]
    # Reduce to 1 double
    vmovapd %xmm0, %xmm1
    vshufpd $0x01, %xmm0, %xmm0, %xmm1  # xmm1 = [a1+a3, a0+a2]
    vaddsd %xmm1, %xmm0, %xmm0          # xmm0[0] = (a0+a2) + (a1+a3)

    # Handle remainder if any
    test %rdx, %rdx
    jz .Ldone_remainder

.Lscalar_tail:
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
