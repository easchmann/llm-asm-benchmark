/* double dot(long n, const double *x, const double *y) */
.section .text
.globl dot
.type dot, @function
dot:
    /* System V AMD64 ABI: RDI=n, RSI=x, RDX=y, return in XMM0 */

    /* Compute vector loop count (n/4) and remainder (n%4) */
    mov     %rdi, %rcx            /* RCX = n */
    shr     $2, %rcx              /* RCX = n >> 2 (number of 4-element chunks) */
    mov     %rdi, %r8
    and     $3, %r8               /* R8 = n & 3 (remainder elements) */

    /* Zero the vector accumulator (YMM0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop: process 4 doubles per iteration */
    test    %rcx, %rcx
    jz      .Lhorizontal_reduce   /* skip if no full vectors */

.Lvector_loop:
    vmovupd (%rsi), %ymm1         /* load 4 doubles from x */
    vmovupd (%rdx), %ymm2         /* load 4 doubles from y */
    vmulpd  %ymm2, %ymm1, %ymm1   /* element-wise multiply: x * y */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate into YMM0 */
    add     $32, %rsi             /* advance x by 4*8 bytes */
    add     $32, %rdx             /* advance y by 4*8 bytes */
    dec     %rcx
    jnz     .Lvector_loop

    /* Horizontal reduction of YMM0 to XMM0 */
.Lhorizontal_reduce:
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits -> XMM1 */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add low and high halves (two partial sums) */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add -> both lanes hold total sum */

    /* Scalar cleanup loop for remainder elements (0 to 3) */
    test    %r8, %r8
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1             /* load x[i] */
    vmulsd  (%rdx), %xmm1, %xmm1      /* multiply by y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0       /* accumulate into low lane of XMM0 */
    add     $8, %rsi                  /* advance x by 8 bytes */
    add     $8, %rdx                  /* advance y by 8 bytes */
    dec     %r8
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
