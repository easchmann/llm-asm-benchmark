.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    xorps %xmm0, %xmm0          # zero accumulator (low 128-bit)
    vzeroall                    # zero all ymm registers (safe & fast)

    movq %rdi, %rax             # rax = n
    shrq $2, %rax               # main_iter = floor(n/4)
    movq %rdi, %rcx
    andq $3, %rcx               # rem = n % 4

    testq %rax, %rax
    jz .Lremainder              # if main_iter == 0 skip vector loop

    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0.0

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    decq %rax
    jnz .Lvector_loop

    # Horizontal reduction of ymm0 -> xmm0 low lane
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # sum in low 64 bits

    jmp .Lcheck_rem

.Lremainder:
    xorps %xmm0, %xmm0             # scalar sum = 0.0

.Lcheck_rem:
    testq %rcx, %rcx
    jz .Lsqrt

.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_loop

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

.section .note.GNU-stack,"",@progbits
