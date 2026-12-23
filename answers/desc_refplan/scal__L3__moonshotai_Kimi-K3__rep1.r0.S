/* scal(long n, double a, double *x)
 * Multiplies every element of x by a, in place.
 *
 * System V AMD64 calling convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *
 * Clobbers: rax, rcx, xmm1, ymm0/ymm1 (all caller-saved).
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd    %xmm0, %ymm0        /* ymm0 = { a, a, a, a } */
    movq            %rdi, %rax
    andq            $-4, %rax           /* rax = n & -4 (vector-part end index) */
    xorl            %ecx, %ecx          /* i = 0 */

    cmpq            %rax, %rcx
    jge             .Lscalar_test       /* skip vector part if n < 4 */

.Lvector:                               /* x[i..i+3] *= a */
    vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rcx,8)
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jl              .Lvector

.Lscalar_test:
    cmpq            %rdi, %rcx
    jge             .Ldone              /* no remainder if n % 4 == 0 */

.Lscalar:                               /* remaining n & 3 elements */
    vmovsd          (%rsi,%rcx,8), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi,%rcx,8)
    incq            %rcx
    cmpq            %rdi, %rcx
    jl              .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
