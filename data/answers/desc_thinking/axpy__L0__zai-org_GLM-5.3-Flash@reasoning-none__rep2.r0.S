/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 *   y[i] = a * x[i] + y[i]   for 0 <= i < n
 *
 * System V AMD64 registers on entry:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * Leaf function: no calls, no frame pointer, xmm/ymm are caller-saved,
 * scratch belongs to the red zone (128 bytes below %rsp).
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* ymm0 = {a,a,a,a}: spill 'a' into the red zone and broadcast it. */
        vmovsd      %xmm0, -8(%rsp)
        vbroadcastsd -8(%rsp), %ymm0

        /* ---- main loop: 8 doubles (2 x ymm) per iteration ---- */
.Lloop8:
        cmp         $8, %rdi                /* n >= 8 ?                    */
        jb          .Lloop4
        vmovupd     (%rsi), %ymm1           /* x[0..3]                     */
        vmovupd     32(%rsi), %ymm2         /* x[4..7]                     */
        vmulpd      %ymm1, %ymm0, %ymm1     /* a * x[0..3]                 */
        vmulpd      %ymm2, %ymm0, %ymm2     /* a * x[4..7]                 */
        vaddpd      (%rdx), %ymm1, %ymm1    /* + y[0..3]                   */
        vaddpd      32(%rdx), %ymm2, %ymm2  /* + y[4..7]                   */
        vmovupd     %ymm1, (%rdx)           /* y[0..3] = result            */
        vmovupd     %ymm2, 32(%rdx)         /* y[4..7] = result            */
        add         $64, %rsi
        add         $64, %rdx
        sub         $8, %rdi
        jmp         .Lloop8

        /* ---- secondary loop: 4 doubles (1 x ymm) per iteration ---- */
.Lloop4:
        cmp         $4, %rdi                /* n >= 4 ?                    */
        jb          .Ltail
        vmovupd     (%rsi), %ymm1           /* x[0..3]                     */
        vmulpd      %ymm1, %ymm0, %ymm1     /* a * x[0..3]                 */
        vaddpd      (%rdx), %ymm1, %ymm1    /* + y[0..3]                   */
        vmovupd     %ymm1, (%rdx)           /* y[0..3] = result            */
        add         $32, %rsi
        add         $32, %rdx
        sub         $4, %rdi
        jmp         .Lloop4

        /* ---- scalar tail: remaining 0..3 elements ---- */
.Ltail:
        test        %rdi, %rdi
        je          .Ldone
        vmovsd      (%rsi), %xmm1           /* x[i]                        */
        vmulsd      %xmm1, %xmm0, %xmm1     /* a * x[i]                    */
        vaddsd      (%rdx), %xmm1, %xmm1    /* + y[i]                      */
        vmovsd      %xmm1, (%rdx)           /* y[i] = result               */
        add         $8, %rsi
        add         $8, %rdx
        sub         $1, %rdi
        jmp         .Ltail

.Ldone:
        vzeroupper                          /* clear dirty upper YMM state  */
        ret

        .size   axpy, .-axpy
