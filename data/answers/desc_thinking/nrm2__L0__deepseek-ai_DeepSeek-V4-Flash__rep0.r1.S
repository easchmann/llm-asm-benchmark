    .text
    .globl nrm2

nrm2:
    # SysV: n in %rdi, x in %rsi
    # Use AVX2 for 4-way vectorization

    vxorpd %ymm0, %ymm0, %ymm0    # s = 0.0 in ymm0 (4 doubles)
    
    # Handle vectorizable part (4 doubles at a time)
    mov %rdi, %rax                # copy n
    shr $2, %rax                  # n / 4
    je .Lscalar_loop              # if n < 4, skip vector loop
    
    .align 16
.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1    # square each
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    add $32, %rsi                 # advance pointer
    dec %rax
    jnz .Lvector_loop
    
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2 # high 2 doubles
    vaddpd %xmm2, %xmm0, %xmm0    # sum low+high
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal add
    vmovapd %xmm0, %xmm1          # move result to xmm1 (use vmovapd)
    vzeroupper
    jmp .Lcheck_remainder

.Lscalar_loop:
    vxorpd %xmm1, %xmm1, %xmm1    # s = 0.0 (scalar)

.Lcheck_remainder:
    and $3, %rdi                  # n % 4
    je .Ldone
    
.Lremainder_loop:
    movsd (%rsi), %xmm0           # load double
    mulsd %xmm0, %xmm0            # square
    addsd %xmm0, %xmm1            # accumulate
    add $8, %rsi
    dec %rdi
    jnz .Lremainder_loop

.Ldone:
    # sqrt(xmm1)
    sqrtsd %xmm1, %xmm0
    ret
