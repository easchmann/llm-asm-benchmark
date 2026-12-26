.text
.globl scal
.type scal, @function

scal:
    /* 
     * System V AMD64 calling convention:
     *   RDI = n (long)
     *   RSI = x (double *)
     *   XMM0 = a (double)
     * Return: void
     */
    mov     rax, rsi            /* rax = pointer to current element */
    mov     rcx, rdi            /* rcx = n */
    shr     rcx, 2              /* rcx = n / 4 (vector loop count) */
    and     rdi, 3              /* rdi = n % 4 (remainder count) */

    vbroadcastsd ymm0, xmm0     /* ymm0 = {a, a, a, a} */

    test    rcx, rcx
    jz      .Lremainder

.Lvector_loop:
    vmovupd ymm1, [rax]         /* load 4 doubles */
    vmulpd  ymm1, ymm1, ymm0    /* multiply by a */
    vmovupd [rax], ymm1         /* store 4 doubles */
    add     rax, 32             /* advance pointer by 32 bytes */
    dec     rcx
    jnz     .Lvector_loop

.Lremainder:
    test    rdi, rdi
    jz      .Ldone
    mov     rcx, rdi            /* rcx = remainder count (1..3) */

.Lscalar_loop:
    vmovsd  xmm1, [rax]         /* load 1 double */
    vmulsd  xmm1, xmm1, xmm0    /* multiply by a */
    vmovsd  [rax], xmm1         /* store 1 double */
    add     rax, 8              /* advance pointer by 8 bytes */
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                  /* clear upper YMM state for caller */
    ret

.size scal, .-scal
