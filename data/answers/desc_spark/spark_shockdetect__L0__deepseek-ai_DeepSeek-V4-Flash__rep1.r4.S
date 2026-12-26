    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Save arguments that we need across the loop */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* q */
    movq    %rcx, %r14        /* shock */
    movsd   %xmm2, %xmm3      /* tiny */

    /* i = 0 */
    xorl    %r15d, %r15d

.Lloop:
    cmpq    %r12, %r15        /* i < n */
    jge     .Ldone

    /* ---- compute minp and minc over ii = i-1, i, i+1 ---- */
    leaq    -1(%r15), %r10    /* ii = i-1 */
    leaq    2(%r15), %r11     /* boundary: ii <= i+1 */
    
    movsd   .Ldbl_max(%rip), %xmm6   /* minp = DBL_MAX */
    movsd   .Ldbl_max(%rip), %xmm7   /* minc = DBL_MAX */

.Liinloop:
    cmpq    %r11, %r10
    jge     .Liiend

    /* compute base address: &q[7*(ii+1)] */
    movq    %r10, %rax
    addq    $1, %rax          /* ii+1 */
    imulq   $7, %rax          /* 7*(ii+1) */
    leaq    (%r13,%rax,8), %rbx  /* q + 7*(ii+1)*8 */

    /* p = Q(ii, PRES) at offset 32 */
    movsd   32(%rbx), %xmm0
    /* update minp */
    ucomisd %xmm0, %xmm6
    jbe     .Lskipminp
    movsd   %xmm0, %xmm6
.Lskipminp:

    /* c = sqrt(GAMC*PRES / max(DENS, tiny)) */
    movsd   0(%rbx), %xmm1    /* DENS */
    comisd  %xmm3, %xmm1
    ja      .Ldens_ok
    movsd   %xmm3, %xmm1
.Ldens_ok:
    movsd   48(%rbx), %xmm2   /* GAMC */
    mulsd   %xmm0, %xmm2      /* GAMC * PRES */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2      /* c */

    /* update minc */
    ucomisd %xmm2, %xmm7
    jbe     .Lskipminc
    movsd   %xmm2, %xmm7
.Lskipminc:

    incq    %r10
    jmp     .Liinloop
.Liiend:

    /* ---- compute divv = 0.5*(Q(i+1,VELX)-Q(i-1,VELX)) ---- */
    leaq    1(%r15), %rax     /* i+1 */
    leaq    -1(%r15), %rcx    /* i-1 */
    
    imulq   $7, %rax
    imulq   $7, %rcx
    
    /* Q(i+1, VELX) at offset 8, Q(i-1, VELX) at offset 8 */
    movsd   8(%r13,%rax,8), %xmm0
    movsd   8(%r13,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    movsd   %xmm0, %xmm4     /* divv */

    /* ---- compute gradp = |0.5*(Q(i+1,PRES)-Q(i-1,PRES))| ---- */
    movsd   32(%r13,%rax,8), %xmm0
    movsd   32(%r13,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, %xmm5     /* gradp */

    /* ---- condition: gradp >= 0.5*minp AND -(0.1*minc) >= divv ---- */
    /* First condition: gradp >= 0.5*minp */
    mulsd   .Lhalf(%rip), %xmm6
    ucomisd %xmm6, %xmm5
    jb      .Lfalse

    /* Second condition: -(0.1*minc) >= divv  <=>  divv <= -0.1*minc */
    movsd   .Ltenth(%rip), %xmm0
    mulsd   %xmm0, %xmm7     /* 0.1*minc */
    xorpd   .Lsignbit(%rip), %xmm7  /* -0.1*minc */
    ucomisd %xmm7, %xmm4     /* compare divv with -0.1*minc */
    ja      .Lfalse          /* if divv > -0.1*minc, fail */

    /* true */
    movq    $1, (%r14,%r15,8)  /* shock[i] = 1 */
    jmp     .Lcont

.Lfalse:
    movq    $0, (%r14,%r15,8)  /* shock[i] = 0 */

.Lcont:
    incq    %r15
    jmp     .Lloop

.Ldone:
    /* restore registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.Ldbl_max:
    .double 1.7976931348623157e+308
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1
.Labsmask:
    .quad 0x7fffffffffffffff
.Lsignbit:
    .quad 0x8000000000000000
