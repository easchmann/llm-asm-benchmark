.globl scal
.text
.type scal,@function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    test %rdi, %rdi
    jle .Ldone

    vmovsd %xmm0, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1      /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm2  /* ymm2 = [a,a,a,a] */

    xor %rcx, %rcx             /* i = 0 */

    /* Process in chunks of 4 doubles with AVX */
    mov %rdi, %rax
    and $-4, %rax              /* rax = n rounded down to multiple of 4 */
    cmp $4, %rax
    jl .Ltail_setup

.Lavx_loop:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx,8)
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lavx_loop

.Ltail_setup:
    cmp %rdi, %rcx
    jge .Ldone

.Ltail_loop:
    vmovsd (%rsi,%rcx,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
