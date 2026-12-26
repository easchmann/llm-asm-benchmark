/* dot product: sum of x[i]*y[i] for i=0..n-1 */
.text
.globl dot
dot:
    /* rdi = n, rsi = x, rdx = y */
    movq    %rdi, %rcx           /* rcx = n */
    shrq    $2, %rcx             /* rcx = floor(n/4) */
    andl    $3, %edi             /* edi = n % 4 (remainder) */
    vxorpd  %ymm0, %ymm0, %ymm0  /* sum = 0 */
    testq   %rcx, %rcx
    jz      .Ltail

    /* process 4 elements per iteration */
.Lloop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1  /* ymm1 = x * y */
    vaddpd  %ymm1, %ymm0, %ymm0  /* sum += ymm1 */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop

.Ltail:
    /* reduce ymm0 to scalar double */
    vextractf128 $1, %ymm0, %xmm1  /* high 128 bits */
    vextractf128 $0, %ymm0, %xmm0  /* low  128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0    /* xmm0 = low + high */
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0[0] = sum of both */

    /* handle remaining elements (n % 4) */
    testl   %edi, %edi
    jz      .Ldone
    vxorpd  %xmm1, %xmm1, %xmm1    /* tail sum = 0 */
.Ltail_loop:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %edi
    jnz     .Ltail_loop
    addsd   %xmm1, %xmm0           /* add tail to total */

.Ldone:
    vzeroupper
    ret
