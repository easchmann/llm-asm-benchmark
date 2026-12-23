/* Export */

    .globl  axpy
    .text
    .type axpy,@function
    .p2align 4

axpy:
    /* Arguments:    rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* Broadcast the scalar 'a' into all 4 lanes of ymm0 */
    vbroadcastsd ymm0, xmm0

    /* Main vector loop: processes 4 doubles (32 bytes) per iteration */
    .p2align 4
.loop_vec:
    cmpq        $4, %rdi
    jb          .tail_vec

    vmovupd     (%rsi), %ymm1      /* Load x[i] -> ymm1 */
    vmovupd     (%rdx), %ymm2      /* Load y[i] -> ymm2 */
    vmulpd      %ymm0, %ymm1, %ymm1 /* ymm1 = a * x[i] */
    vaddpd      %ymm2, %ymm1, %ymm1 /* ymm1 = a*x[i] + y[i] */
    vmovupd     %ymm1, (%rdx)      /* Store result to y[i] */

    addq        $4, %rsi
    addq        $4, %rdx
    subq        $4, %rdi
    jmp         .loop_vec

    /* Handle remaining elements using 2x (SSE2) */
.tail_vec:
    cmpq        $2, %rdi
    jb          .tail_scalar

    vmovupd     (%rsi), %xmm1
    vmovupd     (%rdx), %xmm2
    vmulpd      %xmm0, %xmm1, %xmm1
    vaddpd      %xmm2, %xmm1, %xmm1
    vmovupd     %xmm1, (%rdx)

    addq        $2, %rsi
    addq        $2, %rdx
    subq        $2, %rdi

    /* Handle remaining elements using 1x (Scalar logic) */
    /* Note: For n=1, n=3, n=5 etc. */
    /* If the tail_vec loop ran, we might execute 1 element. */
    /* If n is 1, we start here. */
    /* If n is 0 (invalid per constraints, but safe check) */
    cmpq        $1, %rdi
    jb          .done

    /* Scalar calculation: y = a*x + y */
    vmulsd      (%rsi), %xmm0, %xmm1 /* xmm1 = a * x */
    vaddsd      (%rdx), %xmm1, %xmm1 /* xmm1 = a*x + y */
    vmovsd      %xmm1, (%rdx)

.done:
    vzeroupper
    ret

    .size axpy, .-axpy
