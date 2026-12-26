.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (pointer)

    # Broadcast scalar 'a' from xmm0 to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Check if we have at least 8 elements for unrolled loop
    cmpq $8, %rdi
    jl .Lremainder_4

    # Main loop: process 8 doubles (64 bytes) per iteration
    .p2align 4
.Lvector_loop_8:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm2, 32(%rsi)
    addq $64, %rsi
    subq $8, %rdi
    cmpq $8, %rdi
    jge .Lvector_loop_8

    # Process remainder of 4 elements
.Lremainder_4:
    cmpq $4, %rdi
    jl .Lremainder_1
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    subq $4, %rdi

    # Process remainder of 1, 2, 3 elements
.Lremainder_1:
    testq %rdi, %rdi
    jz .Ldone
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .Lremainder_1

.Ldone:
    # Clean up upper YMM state before returning to SSE code
    vzeroupper
    ret

.size scal, .-scal
