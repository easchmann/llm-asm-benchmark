/* spark_shockdetect.S */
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
    /* Save callee-saved regs */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          /* align stack to 16 bytes after pushes */

    /* 
      We will use:
      rbx = n
      r12 = q pointer (base)
      r13 = shock pointer
      r14 = index counter (i)
      r15 = cell stride = 7*8 = 56
      xmm15 = tiny (constant)
      xmm14 = 0.5 constant
      xmm13 = 0.1 constant
      xmm12 = -0.1 (for div comparison)
    */

    movq %rdi, %rbx        /* n */
    movq %rsi, %r12        /* q base */
    movq %rdx, %r13        /* shock base */
    movsd %xmm0, %xmm15    /* tiny */
    movsd .LC0(%rip), %xmm14  /* 0.5 */
    movsd .LC1(%rip), %xmm13  /* 0.1 */
    mulsd %xmm13, %xmm14   /* 0.05 - unused, we'll just keep 0.1 and 0.5 separately */
    /* restore 0.5 */
    movsd .LC0(%rip), %xmm14
    movsd .LC1(%rip), %xmm13

    /* Precompute constants: */
    /* We need -0.1 for div check: */
    movsd .LC1(%rip), %xmm12   /* 0.1 */
    xorpd %xmm11, %xmm11
    subsd %xmm12, %xmm11       /* -0.1 in xmm11 */
    movapd %xmm11, %xmm12      /* xmm12 = -0.1 */

    /* Loop over i from 0 to n-1 */
    xorl %r14d, %r14d      /* i = 0 */

.Lloop:
    cmpq %rbx, %r14        /* i < n ? */
    jge .Ldone

    /* Compute indices:
       For cell i we need:
       q based offsets: 
       density: offset = 7*(i+1)+0 => 56*(i+1)
       x-vel  : offset = 7*(i+1)+1 => 56*(i+1)+8
       p      : offset = 7*(i+1)+4 => 56*(i+1)+32
       gamma  : offset = 7*(i+1)+5 => 56*(i+1)+40
       We'll also need neighbors i-1, i+1 (careful at edges: n>=1, so i=0 has i-1=-1, i=n-1 has i+1=n; those are guard cells present)
    */

    /* Offsets: 
       base_i = (i+1)*56
       i-1: base_i - 56
       i+1: base_i + 56
    */
    leaq (%r12,%r14,8), %r8    /* r8 = q + 8*i (we'll multiply by 7 later?) Better: compute byte offsets directly */
    /* Compute byte offset for density of cell i: (i+1)*56 + 0 */
    movq %r14, %rax
    incq %rax                /* i+1 */
    imulq $56, %rax, %rax    /* (i+1)*56 */
    addq %r12, %rax          /* ptr to density of cell i */

    /* Store pointers for easy access: */
    movq %rax, %r9           /* ptr to density i */
    leaq 8(%rax), %r10       /* ptr to ux i */
    leaq 32(%rax), %r11      /* ptr to p i */
    leaq 40(%rax), %rsi      /* ptr to gamma i */

    /* Neighbors: */
    leaq -56(%rax), %rcx     /* density i-1 */
    leaq -48(%rcx), %r8      /* ux i-1? Actually ux is offset +8 from density, so -56+8 = -48 from density i */
    /* But we can compute directly later; let's store pointers properly */

    /* ------------------- Compute c[j] for j = i-1, i, i+1 -------------- */
    /* We'll compute c array into vector regs: xmm0 = c[i-1], xmm1 = c[i], xmm2 = c[i+1] */
    /* We'll compute c = sqrt(gamma*p / max(rho, tiny)) */

    /* c[i-1]: */
    movq -56(%r12,%r14,8), %rax  /* Not correct; we need base index. Let's use direct computation */

    /* Cleaner: use index i to compute cell start offset = (i+1)*56 */
    movq %r14, %rax
    incq %rax
    imulq $56, %rax, %rax
    addq %r12, %rax          /* rax = &q[7*(i+1)+0] */

    /* c[i-1] */
    movq %rax, %r8
    subq $56, %r8            /* r8 = &density[i-1] */
    /* load density, ux, p, gamma for i-1 */
    movsd (%r8), %xmm0       /* rho[i-1] */
    movsd 32(%r8), %xmm1     /* p[i-1] */
    movsd 40(%r8), %xmm2     /* gamma[i-1] */
    /* max(rho, tiny) */
    maxsd %xmm15, %xmm0
    /* compute gamma*p */
    mulsd %xmm2, %xmm1       /* gamma*p */
    divsd %xmm0, %xmm1       /* (gamma*p)/maxrho */
    sqrtsd %xmm1, %xmm0      /* c[i-1] in xmm0 */

    /* c[i] */
    movsd (%rax), %xmm1      /* rho[i] */
    movsd 32(%rax), %xmm3    /* p[i] */
    movsd 40(%rax), %xmm4    /* gamma[i] */
    maxsd %xmm15, %xmm1
    mulsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm1      /* c[i] in xmm1 */

    /* c[i+1] */
    leaq 56(%rax), %r8       /* ptr density[i+1] */
    movsd (%r8), %xmm2       /* rho[i+1] */
    movsd 32(%r8), %xmm3     /* p[i+1] */
    movsd 40(%r8), %xmm4     /* gamma[i+1] */
    maxsd %xmm15, %xmm2
    mulsd %xmm4, %xmm3
    divsd %xmm2, %xmm3
    sqrtsd %xmm3, %xmm2      /* c[i+1] in xmm2 */

    /* Now compute cmin = min(c[i-1], c[i], c[i+1]) */
    minsd %xmm1, %xmm0       /* min(c[i-1], c[i]) */
    minsd %xmm2, %xmm0       /* min(... , c[i+1]) -> cmin in xmm0 */

    /* Compute pmin = min(p[i-1], p[i], p[i+1]) */
    movsd -24(%rax), %xmm1   /* p[i-1] (since p offset = 32, so -56+32 = -24 from density base) */
    movsd 32(%rax), %xmm2    /* p[i] */
    movsd 88(%rax), %xmm3    /* p[i+1] (56+32=88) */
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1       /* pmin in xmm1 */

    /* Compute div = 0.5 * (u[i+1] - u[i-1]) */
    movsd -48(%rax), %xmm2   /* ux[i-1] (offset -56+8 = -48) */
    movsd 64(%rax), %xmm3    /* ux[i+1] (56+8=64) */
    subsd %xmm2, %xmm3
    mulsd %xmm14, %xmm3      /* *0.5 -> div in xmm3 */

    /* Compute grad = |0.5*(p[i+1] - p[i-1])| */
    movsd 88(%rax), %xmm4    /* p[i+1] */
    movsd -24(%rax), %xmm5   /* p[i-1] */
    subsd %xmm5, %xmm4
    mulsd %xmm14, %xmm4      /* *0.5 */
    andpd .LC2(%rip), %xmm4  /* absolute value (mask all but sign) */
    /* grad in xmm4 */

    /* Condition 1: grad >= 0.5 * pmin */
    movsd %xmm14, %xmm5
    mulsd %xmm1, %xmm5       /* 0.5 * pmin in xmm5 */
    comisd %xmm5, %xmm4      /* compare grad (xmm4) with xmm5 */
    setae %al                /* grad >= 0.5*pmin ? */

    /* Condition 2: -(0.1*cmin) >= div */
    /* That is: div <= -0.1*cmin */
    mulsd %xmm0, %xmm12      /* 0.1*cmin (we had -0.1 in xmm12) -> multiply gives -0.1*cmin */
    /* Wait xmm12 = -0.1, so multiply cmin => -0.1*cmin */
    comisd %xmm3, %xmm12     /* compare -0.1*cmin (xmm12) with div (xmm3) */
    setae %cl                /* if -0.1*cmin >= div then cl=1 */

    /* Both conditions -> shock[i] = 1 else 0 */
    andl %ecx, %eax
    movslq %eax, %rax
    movq %rax, (%r13,%r14,8) /* store result */

    /* Reset xmm12 to -0.1 for next iteration */
    movsd .LC1(%rip), %xmm12
    xorpd %xmm11, %xmm11
    subsd %xmm12, %xmm11
    movapd %xmm11, %xmm12

    /* Increment i */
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
    .quad 0x7FFFFFFFFFFFFFFF  /* mask for absolute value of double */
