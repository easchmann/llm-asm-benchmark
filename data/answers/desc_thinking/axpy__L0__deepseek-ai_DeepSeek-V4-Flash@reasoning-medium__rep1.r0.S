    .text
.globl axpy
axpy:
    # Broadcast a into ymm0 (all 4 doubles)
    vbroadcastsd %xmm0, %ymm0
    # Compute n % 4 and n / 4
    movq %rdi, %r8
    andq $3, %r8          # r8 = n % 4
    shrq $2, %rdi         # rdi = n / 4
    # If no 4-element blocks, skip vector loop
    testq %rdi, %rdi
    jz .Lremainder
.Lvector_loop:
    # Load 4 x values and 4 y values, compute a*x+y, store back
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm1   # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx)
    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    # Decrement block count and loop if not zero
    decq %rdi
    jnz .Lvector_loop
.Lremainder:
    # Handle remaining elements (r8 = n%4)
    testq %r8, %r8
    jz .Ldone
    # Use rcx as loop counter for remainder
    movq %r8, %rcx
.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    loop .Lscalar_loop
.Ldone:
    vzeroupper
    ret
