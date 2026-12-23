    .text
    .globl dot
dot:
    # n = rdi, x = rsi, y = rdx
    vxorpd %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    movq   %rdi, %rax                 # counter = n

    cmpq   $4, %rax
    jl     .Lscalar_begin             # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1             # load 4 doubles from x
    vmovupd (%rdx), %ymm2             # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1       # elementwise multiplication
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvector_loop

    # Reduce vector accumulator to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # low + upper (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0       # sum both doubles -> xmm0[0]

.Lscalar_begin:
    vxorpd %xmm1, %xmm1, %xmm1        # scalar sum = 0
    testq  %rax, %rax
    jle    .Ldone                     # if no remaining elements, skip

.Lscalar_loop:
    vmovsd (%rsi), %xmm2              # load x[i]
    vmovsd (%rdx), %xmm3              # load y[i]
    vmulsd %xmm3, %xmm2, %xmm2        # product
    vaddsd %xmm2, %xmm1, %xmm1        # scalar sum += product
    addq   $8, %rsi
    addq   $8, %rdx
    decq   %rax
    jne    .Lscalar_loop

.Ldone:
    vaddsd %xmm1, %xmm0, %xmm0        # combine vector and scalar results
    vzeroupper
    ret
