    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    mov %rdi, %rax          # copy n
    and $3, %eax            # remainder = n % 4
    shr $2, %rdi            # rdi = n / 4
    mov %rdi, %rcx          # loop counter = n / 4

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0

    test %rcx, %rcx
    jz .Lno_loop
    .p2align 4
.Lloop:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rsi
    dec %rcx
    jnz .Lloop

.Lno_loop:
    # horizontal sum of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # remainder in eax
    test %eax, %eax
    jz .Ldone
    .p2align 4
.Lrem:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    dec %eax
    jnz .Lrem

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
