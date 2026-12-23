.text
.globl nrm2
.type nrm2, @function
nrm2:
    /* RDI = n, RSI = x */
    /* Initialize four YMM accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Compute loop counts from n */
    mov     %rdi, %rax            /* rax = n */
    mov     %rax, %rcx
    shr     $4, %rcx              /* rcx = n / 16 (main loop iterations) */

    mov     %rax, %rdx
    shr     $2, %rdx              /* rdx = n / 4 */
    and     $3, %rdx              /* rdx = (n / 4) % 4 (remainder vectors) */

    and     $3, %rax              /* rax = n % 4 (scalar remainder) */
    mov     %rax, %r8             /* r8 = scalar remainder count */

    /* Main loop: process 16 doubles (4 YMM vectors) per iteration */
    test    %rcx, %rcx
    jz      .Lrem_vec

.Lmain:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi            /* advance 16 doubles = 128 bytes */
    dec     %rcx
    jnz     .Lmain

.Lrem_vec:
    /* Process remainder vectors (0-3 vectors of 4 doubles each) */
    test    %rdx, %rdx
    jz      .Lreduce

.Lrem_vec_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rsi
    dec     %rdx
    jnz     .Lrem_vec_loop

.Lreduce:
    /* Reduce ymm0-ymm3 to a single scalar sum in xmm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Add high 128 bits to low 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    /* Horizontal add: combines the two doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Now low 64 bits of xmm0 contain the total sum */

    /* Process scalar remainder (0-3 doubles) */
    test    %r8, %r8
    jz      .Lsqrt

.Lrem_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %r8
    jnz     .Lrem_scalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
