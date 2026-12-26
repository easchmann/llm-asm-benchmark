.globl spark_shockdetect
.text

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 */

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Allocate space for c array: (n+2) doubles = (n+2)*8 bytes */
    mov %rdi, %r8           /* r8 = n */
    
    /* Calculate stack space needed for c array */
    mov %r8, %rax
    add $2, %rax            /* n+2 */
    shl $3, %rax            /* (n+2)*8 */
    
    /* Align stack to 16 bytes before allocation */
    /* Current rsp is at (some value) after pushes */
    sub %rax, %rsp
    and $-16, %rsp          /* Align to 16 bytes */
    
    mov %rsi, %r9           /* r9 = q */
    mov %rdx, %r10          /* r10 = shock */
    movsd %xmm0, %xmm15     /* xmm15 = tiny (preserve it) */
    
    /* c array starts at rsp */
    mov %rsp, %r11          /* r11 points to c[-1] */
    
    /* Compute c[j] for j = -1 to n */
    mov $-1, %r12           /* r12 = j (cell index) */
    
.loop_c:
    cmp %r8, %r12           /* if j > n, exit */
    jg .loop_c_done
    
    /* Access q[7*(j+1) + v] where v=0 is rho, v=4 is p, v=5 is gamma */
    mov %r12, %rax
    add $1, %rax            /* j + 1 */
    imul $7, %rax
    imul $8, %rax           /* (j+1)*7*8 */
    
    movsd (%r9, %rax), %xmm1        /* xmm1 = rho[j] */
    movsd 32(%r9, %rax), %xmm2      /* xmm2 = p[j] */
    movsd 40(%r9, %rax), %xmm3      /* xmm3 = gamma[j] */
    
    /* Compute max(rho, tiny) */
    maxsd %xmm15, %xmm1             /* xmm1 = max(rho, tiny) */
    
    /* c[j] = sqrt(gamma[j] * p[j] / max(rho, tiny)) */
    mulsd %xmm2, %xmm3              /* xmm3 = gamma * p */
    divsd %xmm1, %xmm3              /* xmm3 = gamma * p / max(rho, tiny) */
    sqrtsd %xmm3, %xmm3             /* xmm3 = sqrt(...) */
    
    /* Store c[j] in array at r11 + (j+1)*8 */
    mov %r12, %rax
    add $1, %rax                    /* j+1 gives index into c array */
    movsd %xmm3, (%r11, %rax, 8)
    
    inc %r12
    jmp .loop_c
    
.loop_c_done:
    /* Now process shocks for i = 0 to n-1 */
    xor %r12, %r12          /* r12 = i = 0 */
    
.loop_shock:
    cmp %r8, %r12           /* if i >= n, done */
    jge .loop_shock_done
    
    /* Load c[i-1], c[i], c[i+1] from r11 */
    /* c[i-1] is at r11 + (i-1+1)*8 = r11 + i*8 */
    movsd (%r11, %r12, 8), %xmm1       /* c[i-1] */
    movsd 8(%r11, %r12, 8), %xmm2      /* c[i] */
    movsd 16(%r11, %r12, 8), %xmm3     /* c[i+1] */
    
    /* cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1                 /* xmm1 = cmin */
    
    /* Load p and u values */
    /* p[i-1]: q[7*(i-1+1) + 4] = q[7*i + 4] */
    mov %r12, %rax
    imul $7, %rax
    imul $8, %rax                      /* i*7*8 */
    movsd 32(%r9, %rax), %xmm4         /* p[i-1] */
    movsd 8(%r9, %rax), %xmm5          /* u[i-1] */
    
    /* p[i]: q[7*(i+1) + 4] */
    mov %r12, %rax
    add $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm6         /* p[i] */
    
    /* p[i+1]: q[7*(i+2) + 4] */
    mov %r12, %rax
    add $2, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm7         /* p[i+1] */
    
    /* u[i+1]: q[7*(i+2) + 1] */
    mov %r12, %rax
    add $2, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 8(%r9, %rax), %xmm8          /* u[i+1] */
    
    /* pmin = min(p[i-1], p[i], p[i+1]) */
    movsd %xmm4, %xmm9
    minsd %xmm6, %xmm9
    minsd %xmm7, %xmm9                 /* xmm9 = pmin */
    
    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    subsd %xmm4, %xmm7                 /* xmm7 = p[i+1] - p[i-1] */
    mulsd .const_half(%rip), %xmm7     /* xmm7 = 0.5 * (p[i+1] - p[i-1]) */
    andpd .const_abs_mask(%rip), %xmm7 /* xmm7 = grad = |...| */
    
    /* div = 0.5 * (u[i+1] - u[i-1]) */
    subsd %xmm5, %xmm8                 /* xmm8 = u[i+1] - u[i-1] */
    mulsd .const_half(%rip), %xmm8     /* xmm8 = div */
    
    /* Check condition 1: grad >= 0.5 * pmin */
    movsd %xmm9, %xmm10
    mulsd .const_half(%rip), %xmm10    /* xmm10 = 0.5 * pmin */
    
    comisd %xmm10, %xmm7               /* Compare grad >= 0.5*pmin */
    jb .shock_false                    /* If grad < 0.5*pmin, shock = 0 */
    
    /* Check condition 2: -(0.1 * cmin) >= div */
    movsd %xmm1, %xmm10
    mulsd .const_01(%rip), %xmm10      /* xmm10 = 0.1 * cmin */
    xorpd .const_sign_mask(%rip), %xmm10 /* xmm10 = -(0.1 * cmin) */
    
    comisd %xmm8, %xmm10               /* Compare -(0.1*cmin) >= div */
    jb .shock_false                    /* If -(0.1*cmin) < div, shock = 0 */
    
    /* Both conditions true */
    mov $1, %rax
    mov %rax, (%r10, %r12, 8)
    jmp .shock_next
    
.shock_false:
    mov $0, %rax
    mov %rax, (%r10, %r12, 8)
    
.shock_next:
    inc %r12
    jmp .loop_shock
    
.loop_shock_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_half:
    .double 0.5
.const_01:
    .double 0.1
.const_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
.const_sign_mask:
    .quad 0x8000000000000000
