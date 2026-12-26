/* nrm2: Euclidean norm of a double vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* System V: rdi = n, rsi = x */
    /* Compute sum of squares in YMM0 (or XMM0 for scalar) */
    vxorpd %ymm0, %ymm0, %ymm0   /* acc = 0.0 */

    /* Handle multiple of 4 with AVX2, remainder scalar */
    mov %rdi, %rax
    and $3, %eax                  /* n % 4 */
    shr $2, %rdi                  /* n / 4 */

    test %rdi, %rdi
    jz .Lremainder                /* if n < 4, no vector loop */

    /* Vector loop: process 4 doubles at a time */
    xor %ecx, %ecx
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rcx
    dec %rdi
    jnz .Lloop4

    /* Horizontal add of 4 lanes to get total sum */
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    /* Now XMM0 has the full sum in low 64 bits */

    /* Fall through to handle remainder */
.Lremainder:
    test %eax, %eax
    jz .Lsqrt

    /* Remainder: process scalar (n%4 elements) */
    mov %eax, %edx
    xor %ecx, %ecx
.Lloop1:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    dec %edx
    jnz .Lloop1

.Lsqrt:
    sqrtsd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
