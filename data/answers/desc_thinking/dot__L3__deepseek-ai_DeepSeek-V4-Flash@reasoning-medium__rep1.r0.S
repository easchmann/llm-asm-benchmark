    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    # If n < 4, handle with a simple scalar loop.
    cmpq $4, %rdi
    jl  .Lscalar

    # n >= 4: use AVX to process 4 doubles per iteration.
    # r8 = n/4, r9 = n%4
    movq %rdi, %r8
    shrq $2, %r8
    movq %rdi, %r9
    andq $3, %r9

    # Vector accumulator = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Loop counter = n/4
    movq %r8, %rax
    testq %rax, %rax
    jz   .Lno_main_loop

.Lmain_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rax
    jnz  .Lmain_loop

.Lno_main_loop:
    # Horizontal sum of the 4 lanes in ymm0.
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (elements 2,3)
    vaddpd %xmm0, %xmm1, %xmm0         # xmm0 = [0+2, 1+3]
    vunpckhpd %xmm0, %xmm0, %xmm1      # xmm1 = [1+3, 1+3]
    vaddpd %xmm1, %xmm0, %xmm0         # xmm0[0] = total of 4 elements

    # Handle the remainder (0..3 elements) scalar.
    testq %r9, %r9
    jz   .Ldone

.Lremainder:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r9
    jnz  .Lremainder

    jmp  .Ldone

.Lscalar:
    # n < 4: pure scalar loop.
    vxorpd %xmm0, %xmm0, %xmm0
    movq %rdi, %rax
    testq %rax, %rax
    jz   .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rax
    jnz  .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
.section .note.GNU-stack,"",@progbits
