.globl axpy
.text
.p2align 4
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      /* ymm0 = {a,a,a,a} */

    xorq    %rax, %rax             /* rax = current index i */
    movq    %rdi, %r8
    andq    $-4, %r8               /* r8 = n rounded down to multiple of 4 */

.Lvec_loop:
    cmpq    %r8, %rax
    jge     .Lscalar
    vmovupd (%rsi,%rax,8), %ymm1          /* ymm1 = x[i..i+3] */
    vfmadd213pd (%rdx,%rax,8), %ymm0, %ymm1  /* ymm1 = a*ymm1 + y[i..i+3] */
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vfmadd213sd (%rdx,%rax,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
