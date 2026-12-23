    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    .cfi_startproc

    /* System V AMD64 ABI:
       n : rdi (long)
       a : xmm0 (double)
       x : rsi (const double *)
       y : rdx (double *)
    */

    testq   %rdi, %rdi
    jle     .Ldone

    /* Keep x and y pointers in r8/r9, original n in rcx,
       and 'a' in xmm7 so it is never clobbered.            */
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rdi, %rcx
    movsd   %xmm0, %xmm7          /* xmm7 = a */

    /* Broadcast a into xmm6 = [a, a] (SSE3 movddup is safe on x86-64) */
    movddup %xmm0, %xmm6

    cmpq    $2, %rdi
    jb      .Ltail_scalar         /* only 1 element total */

    /* ---- 2-wide loop (SSE2) ---- */
    movq    %rdi, %rax
    shrq    $1, %rax              /* rax = n / 2 */
.Lvloop:
    movupd  (%r8), %xmm1          /* x[i], x[i+1] */
    movupd  (%r9), %xmm2          /* y[i], y[i+1] */
    mulpd   %xmm6, %xmm1          /* a * x */
    addpd   %xmm2, %xmm1          /* a*x + y */
    movupd  %xmm1, (%r9)
    addq    $16, %r8
    addq    $16, %r9
    subq    $1, %rax
    jnz     .Lvloop

    /* n % 2 == 1 ? */
    testq   $1, %rcx
    jz      .Ldone

.Ltail_scalar:
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm7, %xmm1
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9)

.Ldone:
    ret

    .cfi_endproc
    .size   axpy, .-axpy
