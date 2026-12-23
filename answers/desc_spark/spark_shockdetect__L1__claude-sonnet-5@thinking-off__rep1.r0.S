/* call-id: 428469 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * rdi = n
 * rsi = q
 * xmm0 = tiny
 * rdx = shock
 *
 * q layout: 7 doubles per cell, cell index i stored at q[7*(i+1)+v]
 * cells range from -1 to n (n+2 cells total)
 *
 * We compute c[j] for j = -1 .. n into a temporary buffer on the stack,
 * then loop i = 0..n-1 computing shock[i].
 *
 * c array has (n+2) entries; we index c[j] as cbuf[j+1] so that j=-1 -> index 0.
 */

spark_shockdetect:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    /* save args */
    mov %rdi, %r12          /* n */
    mov %rsi, %r13           /* q */
    mov %rdx, %r14            /* shock */
    movsd %xmm0, %xmm8        /* tiny, keep in xmm8 */

    /* allocate stack buffer for c array: (n+2) doubles */
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax             /* bytes = (n+2)*8 */
    /* align stack: reserve rax bytes, keep 16-byte alignment */
    mov %rsp, %rbp
    sub %rax, %rsp
    and $-16, %rsp
    mov %rsp, %r15            /* r15 = cbuf base, index j -> r15 + (j+1)*8 */

    /* compute c[j] for j = -1 .. n  => total n+2 values, loop index k=0..n+1 representing j=k-1 */
    xor %rcx, %rcx            /* k = 0 */
    mov %r12, %rax
    add $2, %rax              /* count = n+2 */
    mov %rax, %rbx            /* rbx = count */

.c_loop:
    cmp %rbx, %rcx
    jge .c_loop_done

    /* cell index j = k - 1 ; offset into q = 7*(j+1) = 7*k */
    mov %rcx, %rdx
    imul $7, %rdx, %rdx
    lea (%r13,%rdx,8), %rax   /* rax -> q[7*k] = start of cell k-1 */

    movsd 0(%rax), %xmm1      /* rho */
    movsd 32(%rax), %xmm2     /* p */
    movsd 40(%rax), %xmm3     /* gamma */

    /* max(rho, tiny) */
    maxsd %xmm8, %xmm1

    /* gamma * p */
    mulsd %xmm3, %xmm2
    /* divide by max(rho,tiny) */
    divsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm2

    /* store into cbuf[k] (since j+1 = k) */
    movsd %xmm2, (%r15,%rcx,8)

    inc %rcx
    jmp .c_loop

.c_loop_done:

    /* main loop i = 0 .. n-1 */
    xor %rcx, %rcx            /* i = 0 */

.main_loop:
    cmp %r12, %rcx
    jge .main_done

    /* cell indices: i-1, i, i+1  -> q offsets 7*(i-1+1)=7*i, 7*(i+1), 7*(i+2) */
    mov %rcx, %rax
    imul $7, %rax, %rax        /* 7*i -> cell i-1 base */
    lea (%r13,%rax,8), %r8     /* r8 -> cell i-1 */
    lea 56(%r8), %r9           /* r9 -> cell i   (7*(i+1)) */
    lea 112(%r8), %r10         /* r10 -> cell i+1 (7*(i+2)) */

    /* p[i-1], p[i], p[i+1] at offset 32 */
    movsd 32(%r8), %xmm0       /* p[i-1] */
    movsd 32(%r9), %xmm1       /* p[i] */
    movsd 32(%r10), %xmm2      /* p[i+1] */

    /* pmin = min(p[i-1],p[i],p[i+1]) */
    movsd %xmm0, %xmm3
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3         /* xmm3 = pmin */

    /* grad = |0.5*(p[i+1]-p[i-1])| */
    movsd %xmm2, %xmm4
    subsd %xmm0, %xmm4         /* p[i+1]-p[i-1] */
    mulsd .LC_half(%rip), %xmm4
    /* abs: AND with mask clearing sign bit */
    andpd .LC_absmask(%rip), %xmm4   /* xmm4 = grad */

    /* c[i-1], c[i], c[i+1] from cbuf: index j+1 => (i-1)+1=i, i+1, i+2 */
    movsd (%r15,%rcx,8), %xmm5        /* c[i-1] = cbuf[i] */
    lea 1(%rcx), %rdx
    movsd (%r15,%rdx,8), %xmm6        /* c[i]   = cbuf[i+1] */
    lea 2(%rcx), %rdx
    movsd (%r15,%rdx,8), %xmm7        /* c[i+1] = cbuf[i+2] */

    movsd %xmm5, %xmm0
    minsd %xmm6, %xmm0
    minsd %xmm7, %xmm0          /* xmm0 = cmin */

    /* u[i-1], u[i+1] at offset 8 */
    movsd 8(%r8), %xmm1        /* u[i-1] */
    movsd 8(%r10), %xmm2       /* u[i+1] */
    subsd %xmm1, %xmm2         /* u[i+1]-u[i-1] */
    mulsd .LC_half(%rip), %xmm2   /* div = 0.5*(u[i+1]-u[i-1]) */

    /* -(0.1*cmin) */
    mulsd .LC_tenth(%rip), %xmm0   /* xmm0 = 0.1*cmin */
    /* condition2: -(0.1*cmin) >= div  <=>  div <= -(0.1*cmin) <=> div + 0.1*cmin <= 0 */
    movsd %xmm2, %xmm1
    addsd %xmm0, %xmm1          /* div + 0.1*cmin */
    /* cond2 = (div + 0.1*cmin) <= 0 */

    /* cond1: grad >= 0.5*pmin */
    mulsd .LC_half(%rip), %xmm3    /* xmm3 = 0.5*pmin */
    /* cond1 = grad >= 0.5*pmin  =>  grad - 0.5*pmin >= 0 */

    /* compare grad >= 0.5*pmin */
    comisd %xmm3, %xmm4
    setae %al                  /* al = 1 if grad >= 0.5*pmin (AE: xmm4 >= xmm3, unsigned-like for unordered safe since no NaN expected) */

    /* compare (div + 0.1*cmin) <= 0 */
    xorpd %xmm2, %xmm2
    comisd %xmm1, %xmm2         /* compare xmm2(0) with xmm1 ; want xmm1 <= 0 i.e. 0 >= xmm1 */
    setae %bl                   /* bl = 1 if 0 >= xmm1, i.e. xmm1 <= 0 */

    and %bl, %al
    movzx %al, %rax
    mov %rax, (%r14,%rcx,8)

    inc %rcx
    jmp .main_loop

.main_done:

    mov %rbp, %rsp

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.LC_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1
