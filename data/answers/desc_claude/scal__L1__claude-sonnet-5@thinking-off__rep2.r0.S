    .globl scal
    .text
    .p2align 4
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = [a,a,a,a] */

    movq    %rdi, %rcx
    movq    %rsi, %rax             /* rax = pointer into x */

    /* process 16 doubles (4 ymm) per iteration */
    movq    %rcx, %rdx
    shrq    $4, %rdx               /* rdx = n / 16 */
    testq   %rdx, %rdx
    jz      .Lrem_setup

.Lloop16:
    vmovupd   (%rax), %ymm1
    vmovupd 32(%rax), %ymm2
    vmovupd 64(%rax), %ymm3
    vmovupd 96(%rax), %ymm4

    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1,   (%rax)
    vmovupd %ymm2, 32(%rax)
    vmovupd %ymm3, 64(%rax)
    vmovupd %ymm4, 96(%rax)

    addq    $128, %rax
    decq    %rdx
    jnz     .Lloop16

.Lrem_setup:
    andq    $15, %rcx              /* remaining elements < 16 */
    testq   %rcx, %rcx
    jz      .Ldone_vzero

    /* process 4 doubles (1 ymm) at a time */
    movq    %rcx, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Lrem_tail

.Lloop4:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rdx
    jnz     .Lloop4

.Lrem_tail:
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Ldone_vzero

    vmovsd  %xmm0, %xmm0, %xmm0     /* ensure low lane holds a (already does) */

.Lscalar_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret
