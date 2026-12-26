        .text
        .globl  scal
        .type   scal, @function
scal:
        /* n in rdi, x in rsi, a in xmm0 (System V ABI) */
        mov     rax, rdi
        and     rax, -4              /* rax = n & -4 : end of vector part */
        vbroadcastsd ymm0, xmm0      /* ymm0 = a in all four lanes */
        xor     ecx, ecx             /* i = 0 */

        test    rax, rax
        je      .Ltail               /* n < 4 : skip vector loop entirely */

.Lvec:
        vmulpd  ymm1, ymm0, [rsi + rcx*8]     /* ymm1 = a * x[i..i+3] */
        vmovupd [rsi + rcx*8], ymm1           /* store back (may be 8-byte aligned only) */
        add     rcx, 4
        cmp     rcx, rax
        jb      .Lvec

.Ltail:
        cmp     rcx, rdi
        jae     .Ldone               /* no remainder */

.Lscalar:
        vmulsd  xmm1, xmm0, [rsi + rcx*8]     /* xmm1 = a * x[i] */
        vmovsd  [rsi + rcx*8], xmm1
        inc     rcx
        cmp     rcx, rdi
        jb      .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   scal, . - scal
