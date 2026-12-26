.text
.globl dot
dot:
    vzeroupper
    movq %rdi, %rcx          # rcx = n
    shrq $2, %rcx            # rcx = n / 4 (number of 4-element blocks)
    vxorpd %xmm0, %xmm0, %xmm0   # scalar result = 0.0
    testq %rcx, %rcx
    jz .Lremainder

    vxorpd %ymm1, %ymm1, %ymm1   # vector accumulator (4 doubles) = 0.0

.Lvector_loop:
    testq %rcx, %rcx
    jz .Lvector_done
    vmovupd (%rsi), %ymm2        # load 4 doubles from x
    vmovupd (%rdx), %ymm3        # load 4 doubles from y
    vmulpd %ymm3, %ymm2, %ymm2   # multiply element-wise
    vaddpd %ymm2, %ymm1, %ymm1   # accumulate
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jmp .Lvector_loop

.Lvector_done:
    vextractf128 $1, %ymm1, %xmm2  # high 2 doubles
    vaddpd %xmm2, %xmm1, %xmm1     # low + high element-wise
    vhaddpd %xmm1, %xmm1, %xmm1    # horizontal add (result in low double)
    vmovapd %xmm1, %xmm0           # move to scalar accumulator

.Lremainder:
    andq $3, %rdi              # rdi = n % 4
    testq %rdi, %rdi
    jz .Ldone
.Lremainder_loop:
    vmovsd (%rsi), %xmm1       # load one double from x
    vmulsd (%rdx), %xmm1, %xmm1 # multiply by one double from y
    vaddsd %xmm1, %xmm0, %xmm0 # accumulate
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lremainder_loop

.Ldone:
    vzeroupper
    ret
