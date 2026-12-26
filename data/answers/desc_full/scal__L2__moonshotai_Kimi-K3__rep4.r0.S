/* void scal(long n, double a, double *x)
 *
 * System V ABI:
 *   rdi  = n   (number of elements, n >= 1)
 *   xmm0 = a   (scalar multiplier)
 *   rsi  = x   (pointer to vector, updated in place)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1.
 * Uses AVX2 (4 doubles per iteration) with a scalar SSE tail.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd    %xmm0, %ymm2        /* ymm2 = {a, a, a, a}          */

    movq            %rdi, %rax
    andq            $-4, %rax           /* rax = n rounded down to mult of 4 */
    xorl            %ecx, %ecx          /* i = 0                        */

    /* ---- vector loop: 4 elements per iteration ---- */
    cmpq            %rax, %rcx
    jae             .Ltail
.Lloop4:
    vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm2, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rcx,8)
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jb              .Lloop4

    /* ---- scalar tail: remaining n % 4 elements ---- */
.Ltail:
    cmpq            %rdi, %rcx
    jae             .Ldone
.Lloop1:
    vmovsd          (%rsi,%rcx,8), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi,%rcx,8)
    incq            %rcx
    cmpq            %rdi, %rcx
    jb              .Lloop1

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
