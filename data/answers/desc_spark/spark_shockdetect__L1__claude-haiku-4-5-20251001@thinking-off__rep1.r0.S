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
    sub $336, %rsp          /* Space for c array: (n+2)*8 bytes, rounded */
    
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    /* Allocate space for c array on stack: c array needs n+2 doubles */
    /* We'll use -336(%rbp) for c if n <= 42 */
    
    mov %rdi, %r8           /* r8 = n */
    mov %rsi, %r9           /* r9 = q */
    movsd %xmm0, -8(%rbp)   /* Save tiny */
    mov %rdx, %r10          /* r10 = shock */
    
    /* Compute c[-1], c[0], ..., c[n] */
    /* c array at rbp - 8*(n+2) */
    lea -16(%rbp), %rax     /* rax points to c[n], go backwards */
    
    mov $-1, %rcx           /* rcx = cell index (starts at -1) */
    
.loop_c:
    cmp %r8, %rcx           /* if rcx > n, exit */
    jg .loop_c_done
    
    /* Access q[7*(rcx+1) + v] */
    mov %rcx, %rax
    add $1, %rax
    imul $7, %rax
    imul $8, %rax           /* Offset into q in bytes */
    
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
    
    /* Store c[rcx] in c array */
    mov %rcx, %rax
    add $1, %rax            /* cell index -> array index */
    movsd %xmm3, -16(%rbp, %rax, 8)  /* c[rcx+1] stored at proper location */
    
    inc %rcx
    jmp .loop_c
    
.loop_c_done:
    /* Now process shocks for i = 0 to n-1 */
    xor %rcx, %rcx          /* rcx = i = 0 */
    
.loop_shock:
    cmp %r8, %rcx           /* if i >= n, done */
    jge .loop_shock_done
    
    /* Get c[i-1], c[i], c[i+1] */
    mov %rcx, %rax
    movsd -16(%rbp, %rax, 8), %xmm1     /* c[i-1] */
    movsd -8(%rbp, %rax, 8), %xmm2      /* c[i] */
    movsd (%rbp, %rax, 8), %xmm3        /* c[i+1] */
    
    /* cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1     /* xmm1 = cmin */
    
    /* Get p[i-1], p[i], p[i+1] and u[i-1], u[i+1] */
    mov %rcx, %rax
    sub $1, %rax
    imul $7, %rax
    imul $8, %rax
    
    movsd 32(%r9, %rax), %xmm2         /* p[i-1] */
    movsd 8(%r9, %rax), %xmm4          /* u[i-1] */
    
    mov %rcx, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm3         /* p[i] */
    
    mov %rcx, %rax
    add $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm5         /* p[i+1] */
    movsd 8(%r9, %rax), %xmm6          /* u[i+1] */
    
    /* pmin = min(p[i-1], p[i], p[i+1]) */
    minsd %xmm3, %xmm2
    minsd %xmm5, %xmm2                 /* xmm2 = pmin */
    
    /* grad = |0.5 * (p[i+1] - p[i-1])| */
    subsd %xmm2, %xmm5                 /* Wait, need to recalculate */
    
    mov %rcx, %rax
    sub $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm7         /* p[i-1] again */
    
    mov %rcx, %rax
    add $1, %rax
    imul $7, %rax
    imul $8, %rax
    movsd 32(%r9, %rax), %xmm8         /* p[i+1] again */
    
    subsd %xmm7, %xmm8                 /* xmm8 = p[i+1] - p[i-1] */
    mulsd .const_half(%rip), %xmm8     /* xmm8 = 0.5 * (p[i+1] - p[i-1]) */
    
    /* Use absolute value */
    movsd %xmm8, %xmm9
    andpd .const_abs_mask(%rip), %xmm9 /* xmm9 = |0.5 * (p[i+1] - p[i-1])| = grad */
    
    /* div = 0.5 * (u[i+1] - u[i-1]) */
    subsd %xmm4, %xmm6                 /* xmm6 = u[i+1] - u[i-1] */
    mulsd .const_half(%rip), %xmm6     /* xmm6 = 0.5 * (u[i+1] - u[i-1]) = div */
    
    /* Check: grad >= 0.5 * pmin AND -(0.1 * cmin) >= div */
    mulsd .const_half(%rip), %xmm2     /* xmm2 = 0.5 * pmin */
    
    comisd %xmm2, %xmm9                /* Compare grad >= 0.5*pmin */
    jb .shock_false
    
    mulsd .const_01(%rip), %xmm1       /* xmm1 = 0.1 * cmin */
    negsd %xmm1                        /* xmm1 = -(0.1 * cmin) */
    
    comisd %xmm6, %xmm1                /* Compare -(0.1*cmin) >= div */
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

.data
.const_half:
    .double 0.5
.const_01:
    .double 0.1
.const_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
