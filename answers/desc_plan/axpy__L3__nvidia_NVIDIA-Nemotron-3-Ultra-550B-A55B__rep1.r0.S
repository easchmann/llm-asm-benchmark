.section .text
.global axpy
.type axpy, @function

axpy:
    /* Broadcast scalar a (in xmm0) to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Compute vector loop count (n/4) and remainder (n%4) */
    mov    %rdi, %rcx          /* rcx = n */
    shr    $2, %rcx            /* rcx = n / 4 */
    and    $3, %rdi            /* rdi = n % 4 */

    /* Vector loop: process 4 doubles per iteration */
    test   %rcx, %rcx
    jz     .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1      /* load 4 doubles from x */
    vmulpd  %ymm0, %ymm1, %ymm1 /* ymm1 = a * x */
    vmovupd (%rdx), %ymm2      /* load 4 doubles from y */
    vaddpd  %ymm2, %ymm1, %ymm1 /* ymm1 += y */
    vmovupd %ymm1, (%rdx)      /* store result to y */

    add    $32, %rsi           /* advance x pointer by 32 bytes */
    add    $32, %rdx           /* advance y pointer by 32 bytes */
    dec    %rcx
    jnz    .Lvector_loop

    /* Remainder loop: process 1 double per iteration */
.Lremainder:
    test   %rdi, %rdi
    jz     .Ldone

.Lscalar_loop:
    movsd  (%rsi), %xmm1       /* load one double from x */
    mulsd  %xmm0, %xmm1        /* xmm1 = a * x (xmm0 low 64 bits still hold a) */
    addsd  (%rdx), %xmm1       /* xmm1 += y */
    movsd  %xmm1, (%rdx)       /* store result to y */

    add    $8, %rsi            /* advance x pointer by 8 bytes */
    add    $8, %rdx            /* advance y pointer by 8 bytes */
    dec    %rdi
    jnz    .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy
