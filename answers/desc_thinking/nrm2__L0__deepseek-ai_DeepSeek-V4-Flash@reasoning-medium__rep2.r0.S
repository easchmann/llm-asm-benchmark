.text
.globl nrm2
.type nrm2, @function
nrm2:
    /* zero vector accumulator (4 doubles) and scalar accumulator */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm2, %xmm2, %xmm2

    /* rcx = n & 3 (remainder), rdi = n / 4 (vector iterations) */
    mov %rdi, %rcx
    and $3, %rcx
    shr $2, %rdi

    test %rdi, %rdi
    jz .L_remainder

.L_vector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    dec %rdi
    jnz .L_vector_loop

.L_remainder:
    test %rcx, %rcx
    jz .L_sum
    mov %rcx, %rdx
.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    add $8, %rsi
    dec %rdx
    jnz .L_scalar_loop

.L_sum:
    /* reduce ymm0: low 128 + high 128, then the two remaining lanes */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $0x01, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    /* add the scalar remainder sum */
    vaddsd %xmm2, %xmm0, %xmm0

    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
.size nrm2, .-nrm2
