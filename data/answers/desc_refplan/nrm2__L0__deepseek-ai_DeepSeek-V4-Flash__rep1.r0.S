.globl nrm2
nrm2:
    # n in rdi, x in rsi
    # clear vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Round down n to nearest multiple of 4
    movq %rdi, %rax
    andq $-4, %rax          # rax = n & -4 (number of vector elements)

    # Vector loop
    xorl %ecx, %ecx         # i = 0
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lvector_done
    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    # Combine lanes of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 contains the sum of all vector lanes in its low 64-bit.

    # Scalar tail loop
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Lscalar_done
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Lscalar_loop

.Lscalar_done:
    # Take square root
    sqrtsd %xmm0, %xmm0
    
    # Lower ymm state before returning (AVX clean-up)
    vzeroupper
    ret
