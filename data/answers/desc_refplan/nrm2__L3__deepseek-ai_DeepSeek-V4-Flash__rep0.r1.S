    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0      /* ymm0 = 0.0 */

    /* rax = n & -4, number of elements for vector loop */
    movq %rdi, %rax
    andq $-4, %rax

    /* rcx = 0 */
    xorl %ecx, %ecx

    /* vector loop: i < rax, step 4 */
.Lvector_loop:
    cmpq %rax, %rcx
    jae .Lvector_done

    /* load 4 doubles */
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1      /* square them */
    vaddpd %ymm1, %ymm0, %ymm0      /* accumulate */

    addq $4, %rcx
    jmp .Lvector_loop

.Lvector_done:
    /* reduce 256-bit accumulator to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = sum of all 4 lanes */

    /* Now xmm0 has [a+b, c+d] where a,b,c,d are the original lanes */
    /* Get the top element and add */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = [c+d, c+d] (upper duplicate) */
    vaddpd %xmm1, %xmm0, %xmm0      /* xmm0 = [sum, sum] */

    /* scalar loop for remaining elements */
    cmpq %rdi, %rcx
    jae .Lscalar_done
.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    cmpq %rdi, %rcx
    jb .Lscalar_loop

.Lscalar_done:
    /* take sqrt of scalar result (low lane of xmm0) */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
