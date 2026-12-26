.globl spark_shockdetect

/* 
   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   - rdi: n
   - rsi: q
   - xmm0: tiny (double)
   - rdx: shock pointer
*/

.text
spark_shockdetect:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx          /* n */
    movq %rsi, %r12          /* q base */
    movq %rdx, %r13          /* shock base */
    movsd %xmm0, %xmm15      /* tiny */

    /* constants */
    movsd .LC0(%rip), %xmm14 /* 0.5 */
    movsd .LC1(%rip), %xmm13 /* 0.1 */
    movq .LC2(%rip), %rax    /* abs mask */
    movq %rax, %xmm12

    xorl %r14d, %r14d

.Lloop:
    cmpq %rbx, %r14
    jge .Ldone

    /* compute base offset: q + 56*(i+1) */
    leaq 1(%r14), %rax
    imulq $56, %rax, %rax
    addq %r12, %rax          /* rax = &q[7*(i+1)] */

    /* -- c[i-1] -- */
    movsd -56(%rax), %xmm0   /* rho[i-1] */
    movsd -24(%rax), %xmm1   /* p[i-1] */
    movsd -16(%rax), %xmm2   /* gamma[i-1] */
    maxsd %xmm15, %xmm0
    mulsd %xmm2, %xmm1
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm0      /* c[i-1] */

    /* -- c[i] -- */
    movsd (%rax), %xmm1      /* rho[i] */
    movsd 32(%rax), %xmm2    /* p[i] */
    movsd 40(%rax), %xmm3    /* gamma[i] */
    maxsd %xmm15, %xmm1
    mulsd %xmm3, %xmm2
    divsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm1      /* c[i] */

    /* -- c[i+1] -- */
    movsd 56(%rax), %xmm2    /* rho[i+1] */
    movsd 88(%rax), %xmm3    /* p[i+1] */
    movsd 96(%rax), %xmm4    /* gamma[i+1] */
    maxsd %xmm15, %xmm2
    mulsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    sqrtsd %xmm3, %xmm2      /* c[i+1] */

    /* cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0

    /* -- pmin = min(p[i-1], p[i], p[i+1]) -- */
    movsd -24(%rax), %xmm1   /* p[i-1] */
    movsd 32(%rax), %xmm2    /* p[i] */
    movsd 88(%rax), %xmm3    /* p[i+1] */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1

    /* -- div = 0.5*(u[i+1]-u[i-1]) -- */
    movsd -48(%rax), %xmm2   /* u[i-1] */
    movsd 64(%rax), %xmm3    /* u[i+1] */
    subsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3

    /* -- grad = |0.5*(p[i+1]-p[i-1])| -- */
    movsd 88(%rax), %xmm4
    movsd -24(%rax), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm14, %xmm4
    andpd %xmm12, %xmm4

    /* Condition 1: grad >= 0.5*pmin */
    mulsd %xmm14, %xmm1
    comisd %xmm1, %xmm4
    setae %al

    /* Condition 2: -(0.1*cmin) >= div */
    mulsd %xmm13, %xmm0
    xorpd %xmm5, %xmm5
    subsd %xmm0, %xmm5
    comisd %xmm3, %xmm5
    setae %cl

    andl %ecx, %eax
    movslq %eax, %rax
    movq %rax, (%r13,%r14,8)

    incq %r14
    jmp .Lloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.LC0:
    .double 0.5
.LC1:
    .double 0.1
.LC2:
    .quad 0x7FFFFFFFFFFFFFFF
