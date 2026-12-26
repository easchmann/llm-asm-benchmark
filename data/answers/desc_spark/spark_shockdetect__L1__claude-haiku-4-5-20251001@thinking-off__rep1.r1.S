.globl spark_shockdetect
.text

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 *
 * Memory layout of q:
 * q[7*(i+1)+v] where i ranges from -1 to n, v in {0,1,2,3,4,5,6}
 * v: 0=rho, 1=u, 2=v, 3=w, 4=p, 5=gamma, 6=e
 *
 * We need to compute c[j] for j = -1 to n
 * c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
 *
 * Then for each i = 0 to n-1:
 *   pmin = min(p[i-1], p[i], p[i+1])
 *   cmin = min(c[i-1], c[i], c[i+1])
 *   div = 0.5 * (u[i+1] - u[i-1])
 *   grad = |0.5 * (p[i+1] - p[i-1])|
 *   shock[i] = 1 if (grad >= 0.5*pmin) AND (-(0.1*cmin) >= div), else 0
 */

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    
    /* Allocate space for c array: (n+2) doubles */
    /* We need to store c[-1], c[0], ..., c[n] */
    mov %rdi, %r8           /* r8 = n */
    
    /* Calculate stack space: (n+2)*8, align to 16 */
    mov %r8, %rax
    add $2, %rax            /* n+2 */
    shl $3, %rax            /* (n+2)*8 */
    add $15, %rax
    and $-16, %rax          /* Align to 16 bytes */
    sub %rax, %rsp
    
    mov %rsi, %r9           /* r9 = q */
    movsd %xmm0, -8(%rbp)   /* Save tiny */
    mov %rdx, %r10          /* r10 = shock */
    
    /* c array starts at rsp */
    mov %rsp, %r11          /* r11 points to c[-1] */
    
    /* Compute c[-1], c[0], ..., c[n] */
    mov $-1, %rcx           /* rcx = cell index (starts at -1) */
    
.loop_c:
    cmp %r8, %rcx           /* if rcx > n, exit */
    jg .loop_c_done
    
    /* Access q[7*(rcx+1) + v] */
    mov %rcx, %rax
    add $1, %rax            /* rcx + 1 */
    imul $56, %rax          /* (rcx+1)*7*8 = (rcx+1)*56 */
    
    /* rho at offset 0, p at offset 32, gamma at offset 40 */
    movsd (%r9, %rax), %xmm1        /* xmm1 = rho[rcx] */
    movsd 32(%r9, %rax), %xmm2      /* xmm2 = p[rcx] */
    movsd 40(%r9, %rax), %xmm3      /* xmm3 = gamma[rcx] */
    
    /* Compute max(rho, tiny) */
    movsd -8(%rbp), %xmm4   /* xmm4 = tiny */
    maxsd %xmm4, %xmm1      /* xmm1 = max(rho, tiny) */
    
    /* c = sqrt(gamma * p / max(rho, tiny)) */
    mulsd %xmm2, %xmm3      /* xmm3 = gamma * p */
    divsd %xmm1, %xmm3      /* xmm3 = gamma * p / max(rho, tiny) */
    sqrtsd %xmm3, %xmm3     /* xmm3 = sqrt(...) */
    
    /* Store c[rcx] in c array at r11 + (rcx+1)*8 */
    mov %rcx, %rax
    add $1, %rax            /* Convert to array index (c[-1] is at index 0) */
    movsd %xmm3, (%r11, %rax, 8)
    
    inc %rcx
    jmp .loop_c
    
.loop_c_done:
    /* Now process shocks for i = 0 to n-1 */
    xor %rcx, %rcx          /* rcx = i = 0 */
    
.loop_shock:
    cmp %r8, %rcx           /* if i >= n, done */
    jge .loop_shock_done
    
    /* Get c[i-1], c[i], c[i+1] from r11 */
    mov %rcx, %rax
    movsd (%r11, %rax, 8), %xmm1       /* c[i-1] */
    movsd 8(%r11, %rax, 8), %xmm2      /* c[i] */
    movsd 16(%r11, %rax, 8), %xmm3     /* c[i+1] */
    
    /* cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1     /* xmm1 = cmin */
    
    /* Get p[i-1], p[i], p[i+1] and u[i-1], u[i+1] */
    mov %rcx, %rax
    sub $1, %rax
    add $1, %rax            /* i-1+1 = i */
    imul $56, %rax          /* i*56 */
    
    movsd 32(%r9, %rax), %xmm2         /* p[i-1] */
    movsd 8(%r9, %rax), %xmm4          /* u[i-1] */
    
    mov %rcx, %rax
    add $1, %rax            /* i+1 */
    imul $56, %rax
    movsd 32(%r9, %rax), %xmm3         /* p[i] */
    movsd 8(%r9, %rax), %xmm6          /* u[i+1] */
    
    mov %rcx, %rax
    add $2, %rax            /* i+1+1 = i+2 */
    imul $56, %rax
    movsd 32(%r9, %rax), %xmm5         /* p[i+1] */
    
    /* pmin = min(p[i-1], p[i], p[i+1]) */
    minsd %xmm3, %xmm2
    minsd %xmm5, %xmm2                 /* xmm2 = pmin */
    
    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    /* Need p[i-1] and p[i+1] again */
    mov %rcx, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r9, %rax), %xmm7         /* p[i-1] */
    
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r9, %rax), %xmm8         /* p[i+1] */
    
    subsd %xmm7, %xmm8                 /* xmm8 = p[i+1] - p[i-1] */
    mulsd .const_half(%rip), %xmm8     /* xmm8 = 0.5 * (p[i+1] - p[i-1]) */
    
    /* Take absolute value */
    andpd .const_abs_mask(%rip), %xmm8 /* xmm8 = |...| = grad */
    
    /* div = 0.5 * (u[i+1] - u[i-1]) */
    subsd %xmm4, %xmm6                 /* xmm6 = u[i+1] - u[i-1] */
    mulsd .const_half(%rip), %xmm6     /* xmm6 = 0.5 * (u[i+1] - u[i-1]) = div */
    
    /* Check: grad >= 0.5 * pmin */
    movsd %xmm2, %xmm9
    mulsd .const_half(%rip), %xmm9     /* xmm9 = 0.5 * pmin */
    
    comisd %xmm9, %xmm8                /* Compare grad with 0.5*pmin */
    jb .shock_false
    
    /* Check: -(0.1 * cmin) >= div */
    movsd %xmm1, %xmm7
    mulsd .const_01(%rip), %xmm7       /* xmm7 = 0.1 * cmin */
    
    /* Negate using XOR with sign bit mask */
    xorpd .const_sign_mask(%rip), %xmm7 /* xmm7 = -(0.1 * cmin) */
    
    comisd %xmm6, %xmm7                /* Compare -(0.1*cmin) with div */
    jb .shock_false
    
    /* Both conditions true, shock[i] = 1 */
    mov $1, %rax
    mov %rax, (%r10, %rcx, 8)
    jmp .shock_next
    
.shock_false:
    mov $0, %rax
    mov %rax, (%r10, %rcx, 8)
    
.shock_next:
    inc %rcx
    jmp .loop_shock
    
.loop_shock_done:
    mov %rbp, %rsp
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
