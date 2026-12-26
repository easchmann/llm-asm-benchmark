.text
.globl dot
.type dot, @function
dot:
    vxorpd %ymm0, %ymm0, %ymm0   /* acc = 0.0 */
    mov %rdi, %rax               /* rax = n */
    cmp $4, %rax
    jl .Lscalar_loop            /* if n < 4, skip vector loop */

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1        /* x[0..3] */
    vmovupd (%rdx), %ymm2        /* y[0..3] */
    vmulpd %ymm2, %ymm1, %ymm1   /* x[i] * y[i] for 4 elements */
    vaddpd %ymm1, %ymm0, %ymm0   /* accumulate */
    add $32, %rsi                /* advance x by 4 doubles */
    add $32, %rdx                /* advance y by 4 doubles */
    sub $4, %rax
    cmp $4, %rax
    jge .Lvector_loop

    /* reduce ymm0 to a scalar in xmm0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   /* xmm0 = (s0+s2, s1+s3) */
    vpermilpd $0x01, %xmm0, %xmm1 /* xmm1 = (s1+s3, s0+s2) */
    vaddsd %xmm1, %xmm0, %xmm0   /* s0+s1+s2+s3 */

.Lscalar_loop:
    test %rax, %rax
    je .Ldone

.Lscalar_iter:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jne .Lscalar_iter

.Ldone:
    vzeroupper
    ret
.size dot, .-dot
