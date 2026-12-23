/* nrm2: Euclidean norm (L2) of a double vector */
.text
.globl nrm2
.type nrm2, @function

nrm2:
    /* Input: rdi = n, rsi = x (pointer) */
    vxorpd %ymm0, %ymm0, %ymm0    /* sum4 = 0 (for 4-element chunks) */
    vxorpd %xmm1, %xmm1, %xmm1    /* sum_tail = 0 (for leftover elements) */
    mov    %rdi, %rcx             /* remaining = n */
    xor    %eax, %eax             /* index = 0 */

    /* main loop: process 4 doubles at a time */
    cmp    $4, %rcx
    jb     .Ltail                  /* if n < 4, go to tail */
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2   /* load 4 doubles (unaligned) */
    vmulpd  %ymm2, %ymm2, %ymm2    /* square each */
    vaddpd  %ymm2, %ymm0, %ymm0    /* accumulate into sum4 */
    add     $4, %rax               /* index += 4 */
    sub     $4, %rcx               /* remaining -= 4 */
    cmp     $4, %rcx
    jge     .Lloop4

.Ltail:
    /* handle leftover 0..3 elements */
    test   %rcx, %rcx
    jz     .Lcombine
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm2   /* load one double */
    vmulsd  %xmm2, %xmm2, %xmm2    /* square */
    vaddsd  %xmm2, %xmm1, %xmm1    /* accumulate into sum_tail */
    inc     %rax
    dec     %rcx
    jnz     .Ltail_loop

.Lcombine:
    /* reduce YMM0 (4 lanes) to a scalar and add tail */
    vextractf128 $1, %ymm0, %xmm2   /* extract high 128 bits */
    vaddpd   %xmm2, %xmm0, %xmm0    /* xmm0 = low+high (2 lanes) */
    vhaddpd  %xmm0, %xmm0, %xmm0    /* xmm0[0] = sum of the two lanes */
    vaddsd   %xmm1, %xmm0, %xmm0    /* total sum = sum4 + sum_tail */
    vsqrtsd  %xmm0, %xmm0, %xmm0    /* result = sqrt(total sum) */
    vzeroupper                      /* avoid AVX/SSE transition penalty */
    ret

.section .note.GNU-stack,"",@progbits
