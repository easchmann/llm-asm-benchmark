.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* Zero vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Compute loop count (n/4) and remainder (n%4) */
    mov     %rdi, %rax          /* n */
    shr     $2, %rax            /* n/4 */
    mov     %rax, %rcx          /* loop counter */
    and     $3, %rdi            /* remainder (0-3) */

    /* Vector loop: process 4 elements per iteration */
    test    %rcx, %rcx
    jz      .Lreduce

.Lvec_loop:
    vmovupd (%rsi), %ymm1       /* load 4 doubles */
    vmulpd  %ymm1, %ymm1, %ymm1 /* square */
    vaddpd  %ymm1, %ymm0, %ymm0 /* accumulate */
    add     $32, %rsi           /* advance pointer by 4*8 bytes */
    dec     %rcx
    jnz     .Lvec_loop

.Lreduce:
    /* Horizontal reduction of YMM0 to scalar XMM0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0 /* add low and high halves */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* horizontal add -> sum in low 64 bits */

    /* Remainder handling */
    test    %rdi, %rdi
    jz      .Lsqrt

    cmp     $1, %rdi
    je      .Lrem1
    cmp     $2, %rdi
    je      .Lrem2

    /* Remainder 3: process first two elements */
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* process third element */
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lsqrt

.Lrem2:
    vmovupd (%rsi), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lsqrt

.Lrem1:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
