.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0  # main accumulator = 0

    # Compute main vector iterations = n / 4
    mov %rdi, %rax
    shr $2, %rax                # rax = n / 4
    mov %rax, %rcx              # save iteration count in rcx

    test %rax, %rax
    jz .tail                    # if no full vectors, go to tail

.Lloop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    dec %rcx
    jnz .Lloop

.tail:
    mov %rdi, %rcx
    and $3, %rcx                # rcx = n % 4

    test %rcx, %rcx
    jz .combine

    # Process remaining elements one at a time
.one_left:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    dec %rcx
    jnz .one_left

.combine:
    # Reduce ymm0 horizontally
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Compute sqrt
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret
