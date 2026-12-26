.section .rodata
.align 8
one:
    .double 1.0
zero:
    .double 0.0
abs_mask64:
    .quad 0x7FFFFFFFFFFFFFFF
dbl_max:
    .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    /* rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl */
    /* Compute inv_dx = 1.0 / dx */
    movsd   xmm2, QWORD PTR one[rip]      /* xmm2 = 1.0 */
    divsd   xmm2, xmm0                    /* xmm2 = 1.0 / dx */
    /* max_R = 0.0 */
    movsd   xmm3, QWORD PTR zero[rip]     /* xmm3 = 0.0 */
    /* Load absolute value mask */
    movsd   xmm4, QWORD PTR abs_mask64[rip]  /* xmm4 = abs mask (low 64 bits) */
    /* Check n <= 0 (spec says n>=1, but be safe) */
    test    rdi, rdi
    jle     .Lcheck_zero
    mov     rcx, rdi                      /* rcx = n */
    xor     rax, rax                      /* i = 0 */
.Lloop:
    /* base = q + 7*i*8 = rsi + rax*56 */
    lea     rdx, [rsi + rax*8]            /* rdx = q + 8*rax */
    /* Load rho, u, p, gamma */
    movsd   xmm5, QWORD PTR [rdx]         /* rho */
    movsd   xmm6, QWORD PTR [rdx+8]       /* u */
    movsd   xmm7, QWORD PTR [rdx+32]      /* p */
    movsd   xmm0, QWORD PTR [rdx+40]      /* gamma (reuse xmm0, dx no longer needed) */
    /* a2 = gamma * p / rho */
    mulsd   xmm0, xmm7                    /* gamma * p */
    divsd   xmm0, xmm5                    /* a2 */
    sqrtsd  xmm0, xmm0                    /* a = sqrt(a2) */
    /* s = |u| + a */
    andpd   xmm6, xmm4                    /* absolute value of u */
    addsd   xmm6, xmm0                    /* s */
    /* R_i = s * inv_dx */
    mulsd   xmm6, xmm2                    /* R_i */
    /* max_R = max(max_R, R_i) */
    maxsd   xmm3, xmm6
    inc     rax
    dec     rcx
    jnz     .Lloop
.Lcheck_zero:
    /* if max_R == 0 return DBL_MAX else return cfl / max_R */
    ucomisd xmm3, QWORD PTR zero[rip]
    je      .Lreturn_max
    divsd   xmm1, xmm3                    /* cfl / max_R */
    movapd  xmm0, xmm1
    ret
.Lreturn_max:
    movsd   xmm0, QWORD PTR dbl_max[rip]
    ret
.size spark_cfldt, .-spark_cfldt

.section .note.GNU-stack,"",@progbits
