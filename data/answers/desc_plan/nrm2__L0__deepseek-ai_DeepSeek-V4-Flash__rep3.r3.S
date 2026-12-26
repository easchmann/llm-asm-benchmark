.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator = 0

    # main loop: process floor(n/4) vectors of 4 doubles
    mov %rdi, %rax
    shr $2, %rax                   # rax = n / 4
    test %rax, %rax
    jz .skip_main

    mov %rax, %rcx                 # loop counter
.Lmain:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    dec %rcx
    jnz .Lmain

.skip_main:
    # Horizontal reduction of %ymm0 to a single scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0     # xmm0[0] = a0+a2+a1+a3

    # Tail: process remaining n % 4 elements (0..3) scalar
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz .done

    vxorpd %xmm1, %xmm1, %xmm1    # tail scalar accumulator = 0
.Ltail:
    vmovsd (%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    add $8, %rsi
    dec %rcx
    jnz .Ltail

    vaddsd %xmm1, %xmm0, %xmm0    # add tail sum to vector sum

.done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret
