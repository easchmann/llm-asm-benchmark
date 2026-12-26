/* call-id: 187146 */
/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * q holds n+2 cells (indices -1..n), 7 doubles per cell:
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int energy/vol
 * cell i's values are at q[7*(i+1)+v]
 *
 * shock has n elements (long), shock[i] for 0<=i<n
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = q
 *   xmm0 = tiny
 *   rdx = shock
 */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    /* Save args we need across the first loop */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp        /* align stack (5 pushes = 40 bytes, +8 = 48, 16-aligned from 16-aligned entry) */

    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* q */
    movq    %rdx, %r14      /* shock */

    /* We need n+2 sound speeds, one per cell from -1 to n.
     * Allocate space on stack: (n+2) doubles.
     */
    movq    %r12, %rax
    addq    $2, %rax
    leaq    0(,%rax,8), %rbx    /* rbx = (n+2)*8 bytes */
    /* align to 16 */
    addq    $15, %rbx
    andq    $-16, %rbx
    subq    %rbx, %rsp
    movq    %rsp, %r15      /* r15 = base pointer to c array; c[j] stored at r15 + (j+1)*8, j=-1..n */

    /* tiny is in xmm0; keep it in xmm15 across calls (no calls, but across loop) */
    movsd   %xmm0, %xmm15

    /* Compute c[j] for j = -1 .. n, i.e. loop idx = 0 .. n+1 (idx = j+1) */
    movq    %r12, %rcx
    addq    $2, %rcx        /* count = n+2 */
    xorq    %rax, %rax      /* idx = 0 */
.c_loop:
    cmpq    %rcx, %rax
    jge     .c_loop_done
    /* cell pointer: q + idx*7*8 = q + idx*56 */
    movq    %rax, %r8
    imulq   $56, %r8, %r8
    addq    %r13, %r8       /* r8 = &q[idx*7] */

    movsd   0(%r8), %xmm1    /* rho */
    movsd   32(%r8), %xmm2   /* p */
    movsd   40(%r8), %xmm3   /* gamma */

    /* max(rho, tiny) */
    movsd   %xmm15, %xmm4
    maxsd   %xmm1, %xmm4     /* xmm4 = max(tiny, rho) */

    /* gamma * p */
    mulsd   %xmm2, %xmm3     /* xmm3 = gamma*p */
    divsd   %xmm4, %xmm3     /* xmm3 = gamma*p / max(rho,tiny) */
    sqrtsd  %xmm3, %xmm3     /* c = sqrt(...) */

    /* store at r15 + idx*8 */
    movq    %rax, %r9
    imulq   $8, %r9, %r9
    movsd   %xmm3, (%r15,%r9)

    incq    %rax
    jmp     .c_loop
.c_loop_done:

    /* Now for i = 0 .. n-1:
     * cell indices in q array: i-1 -> idx (i-1+1)=i ; i -> idx i+1 ; i+1 -> idx i+2
     * c array: c[j] stored at r15 + (j+1)*8
     *   c[i-1] at r15 + i*8
     *   c[i]   at r15 + (i+1)*8
     *   c[i+1] at r15 + (i+2)*8
     */
    xorq    %rax, %rax      /* i = 0 */
.main_loop:
    cmpq    %r12, %rax
    jge     .main_loop_done

    /* pointers to q cells for i-1, i, i+1 (idx = i, i+1, i+2) */
    movq    %rax, %r8
    imulq   $56, %r8, %r8
    addq    %r13, %r8       /* r8 = &q[i*7]  == cell (i-1) */
    leaq    56(%r8), %r9    /* r9 = &q[(i+1)*7] == cell i */
    leaq    112(%r8), %r10  /* r10 = &q[(i+2)*7] == cell (i+1) */

    /* p values */
    movsd   32(%r8), %xmm1   /* p[i-1] */
    movsd   32(%r9), %xmm2   /* p[i]   */
    movsd   32(%r10), %xmm3  /* p[i+1] */

    /* pmin = min(p[i-1], p[i], p[i+1]) */
    movsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4     /* xmm4 = pmin */

    /* c values from c array */
    movq    %rax, %r11
    imulq   $8, %r11, %r11
    movsd   (%r15,%r11), %xmm5      /* c[i-1] */
    movsd   8(%r15,%r11), %xmm6     /* c[i] */
    movsd   16(%r15,%r11), %xmm7    /* c[i+1] */

    movsd   %xmm5, %xmm8
    minsd   %xmm6, %xmm8
    minsd   %xmm7, %xmm8     /* xmm8 = cmin */

    /* u values: offset 8 in each cell */
    movsd   8(%r8), %xmm9    /* u[i-1] */
    movsd   8(%r10), %xmm10  /* u[i+1] */

    /* div = 0.5*(u[i+1]-u[i-1]) */
    subsd   %xmm9, %xmm10    /* xmm10 = u[i+1]-u[i-1] */
    movsd   .half(%rip), %xmm11
    mulsd   %xmm11, %xmm10   /* div */

    /* grad = |0.5*(p[i+1]-p[i-1])| */
    subsd   %xmm1, %xmm3     /* xmm3 = p[i+1]-p[i-1] */
    mulsd   %xmm11, %xmm3    /* 0.5*(...) */
    movsd   .absmask(%rip), %xmm12
    andpd   %xmm12, %xmm3    /* grad = abs(...) */

    /* 0.5 * pmin */
    mulsd   %xmm11, %xmm4    /* xmm4 = 0.5*pmin */

    /* -(0.1*cmin) */
    movsd   .onetenth(%rip), %xmm13
    mulsd   %xmm13, %xmm8    /* xmm8 = 0.1*cmin */
    xorpd   .signmask(%rip), %xmm8   /* xmm8 = -(0.1*cmin) */

    /* cond1: grad >= 0.5*pmin  -> xmm3 >= xmm4 */
    comisd  %xmm4, %xmm3
    setae   %cl               /* cl = 1 if grad >= pmin_half */

    /* cond2: -(0.1*cmin) >= div -> xmm8 >= xmm10 */
    comisd  %xmm10, %xmm8
    setae   %ch               /* ch = 1 if ... */

    movzbl  %cl, %edx
    movzbl  %ch, %esi
    andl    %esi, %edx        /* edx = cond1 && cond2 */

    /* store to shock[i] as long (8 bytes) */
    movq    %rdx, %rsi
    movq    %rax, %rdi
    movq    %rsi, (%r14,%rdi,8)

    incq    %rax
    jmp     .main_loop
.main_loop_done:

    /* restore stack: we subtracted rbx earlier for c array */
    addq    %rbx, %rsp
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.half:
    .quad 0x3FE0000000000000   /* 0.5 */
    .quad 0
    .align 16
.onetenth:
    .quad 0x3FB999999999999A   /* 0.1 */
    .quad 0
    .align 16
.absmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .align 16
.signmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
