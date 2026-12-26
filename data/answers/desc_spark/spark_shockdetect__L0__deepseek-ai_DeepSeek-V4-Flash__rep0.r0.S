/* spark_shockdetect.S */
.globl spark_shockdetect

/* 
   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
   - n       : rdi
   - q       : rsi
   - tiny    : xmm0
   - shock   : rdx

   The function computes for each i in [0, n-1]:
     minp, minc over i-1, i, i+1
     divv = 0.5*(Q(i+1,VELX) - Q(i-1,VELX))
     gradp = |0.5*(Q(i+1,PRES) - Q(i-1,PRES))|
     shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
*/

.text
spark_shockdetect:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* save tiny vector in xmm15 (it is in xmm0) */
    vmovapd %xmm0, %xmm15

    /* precompute constants */
    movsd .Lhalf(%rip), %xmm14          /* 0.5 */
    movsd .Ltenth(%rip), %xmm13         /* 0.1 */
    movsd .Ldblmax(%rip), %xmm12        /* DBL_MAX */

    /* we'll keep rdi = n, rsi = q, rdx = shock */

    xorl %ecx, %ecx                     /* i = 0 */

.Lloop:
    cmpq %rdi, %rcx
    jge .Ldone

    /* initialize minp = minc = DBL_MAX */
    vmovapd %xmm12, %xmm8               /* minp */
    vmovapd %xmm12, %xmm9               /* minc */

    /* ii = i-1 .. i+1 */
    leaq -1(%rcx), %r8                  /* ii = i-1 */
    leaq 2(%rcx), %r9                   /* loop up to ii = i+1, but we use ii <= i+1 */

.Liiloop:
    cmpq %r9, %r8
    jge .Liidone

    /* compute Q(ii, DENS) = q[7*(ii+1)+0] */
    leaq 1(%r8), %r10
    imulq $7, %r10, %r10
    leaq (%rsi,%r10,8), %r11           /* address of Q(ii,0) */

    vmovsd (%r11), %xmm0               /* density */
    vmovsd 16(%r11), %xmm1             /* pressure (offset 2 doubles) */
    vmovsd 32(%r11), %xmm2             /* gamma  (offset 4 doubles) */

    /* r = density > tiny ? density : tiny */
    vmovapd %xmm0, %xmm3
    vcmpltsd %xmm15, %xmm3, %xmm4      /* r < tiny ? */
    vblendvpd %xmm4, %xmm15, %xmm0, %xmm3   /* r = (r<tiny) ? tiny : r */

    /* c = sqrt(gamma * pressure / r) */
    vmulsd %xmm2, %xmm1, %xmm5
    vdivsd %xmm3, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5, %xmm5

    /* minp */
    vminsd %xmm1, %xmm8, %xmm8
    /* minc */
    vminsd %xmm5, %xmm9, %xmm9

    incq %r8
    jmp .Liiloop
.Liidone:

    /* compute divv = 0.5*(Q(i+1,VELX) - Q(i-1,VELX)) */
    /* Q(i+1, VELX): index (i+1+1)*7 + 1 = (i+2)*7+1 */
    leaq 2(%rcx), %r10
    imulq $7, %r10, %r10
    leaq (%rsi,%r10,8), %r11
    vmovsd 8(%r11), %xmm1              /* Q(i+1,1) */

    leaq -2(%rcx), %r10                /* i-1-1 = i-2? careful: index (i-1+1)*7 + 1 = i*7+1 */
    imulq $7, %r10, %r10
    leaq (%rsi,%r10,8), %r11
    vmovsd 8(%r11), %xmm2              /* Q(i-1,1) */

    vsubsd %xmm2, %xmm1, %xmm3
    vmulsd %xmm14, %xmm3, %xmm3        /* divv */

    /* compute gradp = |0.5*(Q(i+1,PRES) - Q(i-1,PRES))| */
    /* Q(i+1,PRES): (i+2)*7+4 */
    leaq 2(%rcx), %r10
    imulq $7, %r10, %r10
    leaq (%rsi,%r10,8), %r11
    vmovsd 32(%r11), %xmm4             /* Q(i+1,4) */

    /* Q(i-1,PRES): (i)*7+4 */
    leaq (%rcx), %r10
    imulq $7, %r10, %r10
    leaq (%rsi,%r10,8), %r11
    vmovsd 32(%r11), %xmm5             /* Q(i-1,4) */

    vsubsd %xmm5, %xmm4, %xmm6
    vmulsd %xmm14, %xmm6, %xmm6
    vandpd .Labsmask(%rip), %xmm6, %xmm6   /* abs */

    /* condition: gradp >= 0.5*minp */
    vmulsd %xmm14, %xmm8, %xmm7         /* 0.5*minp */
    vcmpltsd %xmm6, %xmm7, %xmm10       /* (0.5*minp < gradp) ? -1 : 0 */
    vcmpltsd %xmm6, %xmm7, %xmm11       /* copy for not */

    /* condition: -(0.1*minc) >= divv  i.e.  -0.1*minc >= divv */
    vmulsd %xmm13, %xmm9, %xmm10
    vxorpd .Lnegzero(%rip), %xmm10, %xmm10   /* -0.1*minc */
    vcmpltsd %xmm3, %xmm10, %xmm11      /* ( -0.1*minc < divv )? */

    /* We want both:
       gradp >= 0.5*minp   (not (gradp < 0.5*minp) )
       -0.1*minc >= divv   (not ( -0.1*minc < divv) )
    */
    vcmpltsd %xmm6, %xmm7, %xmm10       /* true if gradp < 0.5*minp => false if >= */
    vcmpltsd %xmm3, %xmm10, %xmm11      /* wait, we need to restructure properly */

    /* Let's compute boolean properly:
       bool a = (gradp >= 0.5*minp);
       bool b = (-0.1*minc >= divv);
       shock[i] = a && b;
    */

    /* a: !(gradp < 0.5*minp) */
    vcmpltsd %xmm6, %xmm7, %xmm10      /* xmm10 = (gradp < 0.5*minp)? */
    vxorpd .Lallone(%rip), %xmm10, %xmm10 /* invert -> a mask */

    /* b: !(-0.1*minc < divv) */
    vmulsd %xmm13, %xmm9, %xmm11
    vxorpd .Lnegzero(%rip), %xmm11, %xmm11  /* -0.1*minc */
    vcmpltsd %xmm3, %xmm11, %xmm12      /* (-0.1*minc < divv)? */
    vxorpd .Lallone(%rip), %xmm12, %xmm12  /* invert -> b mask */

    /* combine with and */
    vandpd %xmm12, %xmm10, %xmm13
    /* make 0/1 */
    vmovmskpd %xmm13, %eax
    andl $1, %eax
    movslq %eax, %rax
    movq %rax, (%rdx,%rcx,8)            /* store shock[i] */

    incq %rcx
    jmp .Lloop
.Ldone:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.Lhalf:      .double 0.5
.Ltenth:     .double 0.1
.Ldblmax:    .double 1.7976931348623157e+308   /* DBL_MAX */
.Labsmask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lnegzero:   .quad 0x8000000000000000, 0x8000000000000000
.Lallone:    .quad 0xffffffffffffffff, 0xffffffffffffffff
