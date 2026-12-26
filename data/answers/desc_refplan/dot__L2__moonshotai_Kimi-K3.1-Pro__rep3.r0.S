    .text
    .globl dot
    .type dot, @function
dot:
    # ymm0 holds four independent partial sums.
    vxorpd %ymm0, %ymm0, %ymm0

    # rax = n rounded down to a multiple of four; rcx = element index.
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

.Ldot_vector_loop:
    cmpq %rax, %rcx
    jae .Ldot_reduce

    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rcx
    jmp .Ldot_vector_loop

.Ldot_reduce:
    # Add the upper two lanes to the lower two lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Add the remaining high lane to the low lane.
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Ldot_scalar_loop:
    cmpq %rdi, %rcx
    jge .Ldot_done

    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .Ldot_scalar_loop

.Ldot_done:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
