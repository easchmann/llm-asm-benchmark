        .text
        .globl  scal
        .type   scal, @function
scal:
        /* n in %rdi, x in %rsi, a in %xmm0 (System V ABI) */
        movq    %rdi, %rax
        andq    $-4, %rax              /* %rax = n & -4 : end of vector part */
        vbroadcastsd %xmm0, %ymm0      /* %ymm0 = a in all four lanes */
        xorl    %ecx, %ecx             /* i = 0 */

        testq   %rax, %rax
        je      .Ltail                 /* n < 4 : skip vector loop entirely */

.Lvec:
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1   /* %ymm1 = a * x[i..i+3] */
        vmovupd %ymm1, (%rsi,%rcx,8)          /* store back (may be 8-byte aligned only) */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

.Ltail:
        cmpq    %rdi, %rcx
        jae     .Ldone                 /* no remainder */

.Lscalar:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1   /* %xmm1 = a * x[i] */
        vmovsd  %xmm1, (%rsi,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   scal, . - scal
