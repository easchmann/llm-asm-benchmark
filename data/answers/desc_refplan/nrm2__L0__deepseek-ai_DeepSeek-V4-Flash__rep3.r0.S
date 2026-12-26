/* nrm2: compute the Euclidean norm of a vector */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator = 0 */

    /* rcx = i = 0 */
    xorl %ecx, %ecx

    /* rax = n & ~3  (number of elements for vector loop) */
    movq %rdi, %rax
    andq $-4, %rax

    /* vector loop, 4 elements at a time */
.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lvector_done

    vmovupd (%rsi,%rcx,8), %ymm1    /* load 4 doubles */
    vmulpd %ymm1, %ymm1, %ymm1      /* square each */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */
    addq $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    /* Reduce ymm0 to xmm0 (low lane) */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1 */
    vaddpd %xmm1, %xmm0, %xmm0       /* add to low 128 */
    vmovhlps %xmm0, %xmm0, %xmm1     /* high 64 bits -> xmm1 */
    vaddsd %xmm1, %xmm0, %xmm0       /* add to low 64 */

    /* scalar tail loop */
.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
