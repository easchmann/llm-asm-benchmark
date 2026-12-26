    .text
    .globl dot
dot:
    pushq %rbx
    pushq %rbp

    movq %rdi, %rbx          # save n
    movq %rdi, %rax
    shrq $2, %rax            # rax = n/4 (number of vector groups)
    je .Lremainder

    vxorpd %ymm0, %ymm0, %ymm0   # acc0 = 0
    vxorpd %ymm1, %ymm1, %ymm1   # acc1 = 0

.Lloop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $64, %rsi
    addq $64, %rdx
    decq %rax
    jnz .Lloop

    # Combine accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vzeroupper

    # Handle remainder
    movq %rbx, %rcx
    andq $3, %rcx
    je .Ldone

.Lrem_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lrem_loop
    jmp .Ldone

.Lremainder:
    vxorpd %xmm0, %xmm0, %xmm0   # scalar accumulator = 0

    movq %rbx, %rcx
    andq $3, %rcx
    je .Ldone

    # remainder loop
.Lrem_loop2:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lrem_loop2

.Ldone:
    popq %rbp
    popq %rbx
    ret
