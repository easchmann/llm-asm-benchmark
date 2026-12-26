.text
.globl spark_shockdetect
.type spark_shockdetect,@function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout: q[7*(i+1) + v], v: 0=rho,1=u,2=v,3=w,4=p,5=gamma,6=eint
 * cells range from -1 to n (inclusive), that's n+2 cells total.
 *
 * c buffer: c[k] holds sound speed for cell (k-1), k = 0 .. n+1
 */
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15       /* n */
    movq    %rsi, %r14       /* q base pointer */
    movq    %rdx, %r13       /* shock base pointer */

    /* keep tiny in xmm9 for the whole function (no calls made, safe) */
    movsd   %xmm0, %xmm9

    leaq    2(%r15), %rbp    /* rbp = n+2 = number of cells = count for c[] */

    /* allocate aligned buffer for c[], rbp doubles */
    movq    %rbp, %rax
    shlq    $3, %rax
    addq    $15, %rax
    andq    $-16, %rax
    movq    %rax, %rbp       /* remember allocated size for cleanup (rbp no longer needed) */
    subq    %rax, %rsp
    movq    %rsp, %r12       /* r12 = c buffer base */

    /* number of cells to compute c for = n+2, recompute since rbp reused */
    leaq    2(%r15), %rdi
    movq    %rdi, %rcx       /* rcx = loop bound, use a free reg */

    /* --- compute c[k] for k = 0 .. n+1 --- */
    xorq    %rbx, %rbx
.Lcalc_loop:
    cmpq    %rcx, %rbx
    jge     .Lcalc_done

    movq    %rbx, %rax
    imulq   $7, %rax
    leaq    (%r14,%rax,8), %r8

    movsd   0(%r8), %xmm1    /* rho */
    movsd   32(%r8), %xmm2   /* p */
    movsd   40(%r8), %xmm3   /* gamma */

    movapd  %xmm9, %xmm4
    maxsd   %xmm1, %xmm4      /* xmm4 = max(rho, tiny) */
    mulsd   %xmm2, %xmm3      /* xmm3 = gamma*p */
    divsd   %xmm4, %xmm3      /* xmm3 = gamma*p/max(rho,tiny) */
    sqrtsd  %xmm3, %xmm3

    movsd   %xmm3, (%r12,%rbx,8)

    incq    %rbx
    jmp     .Lcalc_loop

.Lcalc_done:
    /* --- main loop over i = 0 .. n-1 --- */
    xorq    %rbx, %rbx        /* rbx = i */
.Lmain_loop:
    cmpq    %r15, %rbx
    jge     .Lmain_done

    /* c buffer index for cell i-1, i, i+1 is i, i+1, i+2 (since c[k]=cell k-1) */
    leaq    1(%rbx), %rax     /* idx for cell i   -> i+1 */
    leaq    2(%rbx), %r9      /* idx for cell i+1 -> i+2 */
    /* idx for cell i-1 -> i (that's rbx itself) */

    movsd   (%r12,%rbx,8), %xmm4   /* c[i-1] */
    movsd   (%r12,%rax,8), %xmm5   /* c[i]   */
    movsd   (%r12,%r9,8), %xmm6    /* c[i+1] */

    movapd  %xmm4, %xmm0
    minsd   %xmm5, %xmm0
    minsd   %xmm6, %xmm0          /* xmm0 = cmin */

    /* q cell offsets: cell index (i-1,i,i+1) -> q index = 7*(cell+1) = 7*i, 7*(i+1), 7*(i+2) */
    movq    %rbx, %rax
    imulq   $7, %rax
    leaq    (%r14,%rax,8), %r10     /* -> q cell i-1 (q index 7*i) */
    leaq    56(%r10), %r8           /* cell i   (q index 7*(i+1)) = +7*8 */
    leaq    112(%r10), %r11         /* cell i+1 (q index 7*(i+2)) = +14*8 */

    movsd   32(%r10), %xmm1   /* p[i-1] */
    movsd   32(%r8), %xmm2    /* p[i]   */
    movsd   32(%r11), %xmm3   /* p[i+1] */

    movapd  %xmm1, %xmm7
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm7          /* xmm7 = pmin */

    movsd   8(%r10), %xmm4    /* u[i-1] */
    movsd   8(%r11), %xmm5    /* u[i+1] */

    movapd  %xmm3, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   .Lhalf(%rip), %xmm6   /* grad_signed = 0.5*(p[i+1]-p[i-1]) */
    movapd  %xmm6, %xmm8
    andpd   .Labsmask(%rip), %xmm8 /* grad = |...| */

    movapd  %xmm5, %xmm6
    subsd   %xmm4, %xmm6
    mulsd   .Lhalf(%rip), %xmm6   /* div = 0.5*(u[i+1]-u[i-1]) */

    /* threshold1 = 0.5*pmin ; cond1 = grad >= threshold1 */
    movapd  %xmm7, %xmm10
    mulsd   .Lhalf(%rip), %xmm10
    comisd  %xmm10, %xmm8
    setae   %r9b                  /* r9b = 1 if grad >= 0.5*pmin */

    /* threshold2 = -(0.1*cmin) ; cond2 = threshold2 >= div */
    movapd  %xmm0, %xmm11
    mulsd   .Ltenth(%rip), %xmm11
    xorpd   .Lsignmask(%rip), %xmm11   /* negate */
    comisd  %xmm6, %xmm11
    setae   %dil                  /* dil = 1 if -(0.1*cmin) >= div */

    andb    %dil, %r9b
    movzbq  %r9b, %rax

    movq    %rax, (%r13,%rbx,8)

    incq    %rbx
    jmp     .Lmain_loop

.Lmain_done:
    addq    %rbp, %rsp

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Lret:
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.align 16
.Lsignmask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
.align 8
.Lhalf:
    .double 0.5
.align 8
.Ltenth:
    .double 0.1
