/* spark_shockdetect: void spark_shockdetect(long n, const double *q, double tiny, long *shock) */
    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi            /* save n (for later) */
    pushq   %rsi            /* save q pointer */
    pushq   %rdx            /* save tiny (low) */
    pushq   %rcx            /* save shock pointer */

    /* Load tiny into xmm3 */
    movsd   %xmm2, %xmm3

    /* Zero some registers we'll use as loop counters */
    xorl    %r8d, %r8d      /* i = 0 */

.Lloop:
    cmpq    (%rsp), %r8      /* compare i with n (we have n at offset 0 now) */
    jge     .Ldone

    /* ---- compute minp and minc over ii = i-1, i, i+1 ---- */
    leaq    -1(%r8), %r9     /* ii = i-1 */
    movsd   .Ldbl_max(%rip), %xmm6   /* minp = DBL_MAX */
    movsd   .Ldbl_max(%rip), %xmm7   /* minc = DBL_MAX */

    movq    %r9, %r10        /* ii loop */
    leaq    3(%r8), %r11     /* ii <= i+1 -> loop 3 times */
.Liinloop:
    cmpq    %r11, %r10
    jge     .Liiend

    /* compute p = Q(ii, PRES) */
    leaq    4(%r8), %rax     /* not needed, just for clarity */
    /* index spot: base q = 16(%rsp) (after saves) */
    movq    16(%rsp), %r12   /* q */
    leaq    (%r10,%r10,2), %r13   /* 3*ii */
    leaq    (%r13,%r13,2), %r13   /* 9*ii, but we need 7*(ii+1) */
    addq    %r10, %r13
    addq    $7, %r13        /* 7*(ii+1) */
    leaq    (%r12,%r13,8), %r13 /* &q[7*(ii+1)] */
    movsd   32(%r13), %xmm0    /* PRES offset = 4 doubles * 8 = 32 */

    /* p in %xmm0 — update minp */
    ucomisd %xmm0, %xmm6
    ja      .Lskipminp
    movsd   %xmm0, %xmm6
.Lskipminp:

    /* compute c = sqrt(GAMC*PRES / max(DENS, tiny)) */
    movsd   0(%r13), %xmm1    /* DENS */
    comisd  %xmm3, %xmm1
    ja      .Ldens_ok
    movsd   %xmm3, %xmm1
.Ldens_ok:
    movsd   48(%r13), %xmm2   /* GAMC */
    mulsd   %xmm0, %xmm2      /* GAMC * PRES */
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2      /* c */

    /* update minc */
    ucomisd %xmm2, %xmm7
    ja      .Lskipminc
    movsd   %xmm2, %xmm7
.Lskipminc:

    incq    %r10
    jmp     .Liinloop
.Liiend:

    /* ---- compute divv = 0.5*(Q(i+1,VELX)-Q(i-1,VELX)) ---- */
    movq    %r8, %r12
    leaq    1(%r12), %r13     /* i+1 */
    decq    %r12               /* i-1 */

    /* Q(i+1, VELX) */
    leaq    (%r13,%r13,2), %r14
    addq    %r13, %r14
    addq    $7, %r14
    leaq    (%r12,%r12,2), %r15
    addq    %r12, %r15
    addq    $7, %r15

    movq    16(%rsp), %rax   /* q */
    movsd   8(%rax,%r14,8), %xmm0   /* VELX offset = 1*8 */
    movsd   8(%rax,%r15,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    movsd   %xmm0, %xmm4      /* divv */

    /* ---- compute gradp = 0.5*(Q(i+1,PRES)-Q(i-1,PRES)) ---- */
    /* PRES is offset 32 */
    movsd   32(%rax,%r14,8), %xmm0
    movsd   32(%rax,%r15,8), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    /* take absolute value */
    andpd   .Labsmask(%rip), %xmm0
    movsd   %xmm0, %xmm5      /* gradp */

    /* ---- condition: gradp >= 0.5*minp  AND  -(0.1*minc) >= divv ---- */
    /* 0.5*minp */
    mulsd   .Lhalf(%rip), %xmm6
    ucomisd %xmm6, %xmm5
    jb      .Lfalse

    /* 0.1*minc */
    mulsd   .Ltenth(%rip), %xmm7
    /* - (0.1*minc) */
    xorpd   .Lsignbit(%rip), %xmm7
    /* compare - (0.1*minc) >= divv  <=> - (0.1*minc) - divv >= 0 */
    subsd   %xmm4, %xmm7
    xorpd   .Lsignbit(%rip), %xmm7   /* abs of diff? actually compare >= 0 */
    /* simpler: we can compute "neg >= divv" directly */
    movsd   .Lsignbit(%rip), %xmm0
    xorpd   %xmm0, %xmm4     /* -divv */
    /* now check -0.1*minc >= divv <=> 0.1*minc <= -divv */ 
    movsd   %xmm4, %xmm1
    /* easier: recompute positive: check -(0.1*minc) >= divv */
    /* Let's just do: if (divv <= -0.1*minc) */
    movsd   .Lneg(%rip), %xmm0
    mulsd   %xmm0, %xmm7     /* -0.1*minc in xmm7 */
    ucomisd %xmm4, %xmm7
    jb      .Lfalse

    /* true */
    movq    $1, (%rcx,%r8,8)
    jmp     .Lcont

.Lfalse:
    movq    $0, (%rcx,%r8,8)

.Lcont:
    incq    %r8
    jmp     .Lloop

.Ldone:
    /* restore and return */
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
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
.Lneg:
    .double -1.0
.size spark_shockdetect, .-spark_shockdetect
