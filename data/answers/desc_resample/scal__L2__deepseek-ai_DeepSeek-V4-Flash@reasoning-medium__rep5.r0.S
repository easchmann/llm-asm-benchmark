/* scal: x[i] = a * x[i] for i = 0 .. n-1 */
.globl scal
scal:
    /* rdi = n, xmm0 = a, rdx = x */
    vbroadcastsd %xmm0, %ymm1      /* ymm1 = {a, a, a, a} */

    mov %rdi, %rax
    shr $2, %rax                   /* rax = n / 4 (vector iteration count) */
    xor %ecx, %ecx                 /* i = 0 */

    test %rax, %rax
    jz .Ltail

.Lloop:
    vmovupd (%rdx,%rcx,8), %ymm0   /* load 4 doubles */
    vmulpd %ymm0, %ymm1, %ymm0     /* ymm0 = ymm0 * a */
    vmovupd %ymm0, (%rdx,%rcx,8)   /* store result */
    add $4, %rcx
    dec %rax
    jnz .Lloop

.Ltail:
    mov %rdi, %rax
    and $3, %rax                   /* remainder = n % 4 */
    test %rax, %rax
    jz .Ldone

.Ltail_loop:
    vmovsd (%rdx,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2     /* xmm2 = xmm2 * a */
    vmovsd %xmm2, (%rdx,%rcx,8)
    inc %rcx
    dec %rax
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
