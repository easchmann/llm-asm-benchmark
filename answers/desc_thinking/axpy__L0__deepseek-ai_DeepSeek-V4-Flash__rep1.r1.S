.text
.globl axpy
axpy:
    /* System V: RDI=n, XMM0=a, RSI=x, RDX=y */
    vbroadcastsd %xmm0, %ymm0      /* broadcast a to all lanes */

    movq %rdi, %rcx                /* n */
    movq %rsi, %r8                 /* x pointer */
    movq %rdx, %r9                 /* y pointer */

    movq %rcx, %rax
    shrq $2, %rax                  /* number of 4-element blocks */
    je .Lscalar_only               /* if fewer than 4 elements */

.Lvector_loop:
    vmovupd (%r8), %ymm1           /* load x[0..3] */
    vmulpd %ymm0, %ymm1, %ymm1     /* a * x */
    vmovupd (%r9), %ymm2           /* load y[0..3] */
    vaddpd %ymm2, %ymm1, %ymm1     /* a*x + y */
    vmovupd %ymm1, (%r9)           /* store result */

    addq $32, %r8                  /* x += 4 doubles */
    addq $32, %r9                  /* y += 4 doubles */
    decq %rax
    jne .Lvector_loop

    /* remainder = n % 4 */
    movq %rcx, %rax
    andq $3, %rax
    je .Ldone                      /* if n multiple of 4, done */

.Lscalar_loop:
    movsd (%r8), %xmm1             /* load x[i] */
    mulsd %xmm0, %xmm1             /* a * x */
    movsd (%r9), %xmm2             /* load y[i] */
    addsd %xmm2, %xmm1             /* a*x + y */
    movsd %xmm1, (%r9)             /* store result */

    addq $8, %r8
    addq $8, %r9
    decq %rax
    jne .Lscalar_loop
    jmp .Ldone

.Lscalar_only:
    movq %rcx, %rax                /* process all n elements */
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
