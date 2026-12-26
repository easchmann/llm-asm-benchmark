    .text
    .globl spark_flattening
    .type spark_flattening, @function

/* void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Q(i,v) = q[7*((i)+3)+v]  ->  byte offset 56*(i+3) + 8*v
 * DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
 */

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovsd  .LC_one(%rip),   %xmm8     /* 1.0                  */
    vmovsd  .LC_tiny(%rip),  %xmm9     /* 1e-99                */
    vmovsd  .LC_p85(%rip),   %xmm10    /* 0.85                 */
    vmovsd  .LC_den1(%rip),  %xmm11    /* 0.85 - 0.75 (exact)  */
    vmovsd  .LC_p75(%rip),   %xmm12    /* 0.75                 */
    vmovsd  .LC_two(%rip),   %xmm13    /* 1/(0.75-0.25) = 2.0  */
    vxorpd  %xmm14, %xmm14, %xmm14     /* 0.0                  */
    vmovapd .LC_absmask(%rip), %xmm15  /* fabs mask            */

    leaq    168(%rsi), %rcx            /* &Q(0,0) = q + 56*3 */
    xorl    %eax, %eax                 /* i = 0 */

.Louter:
    leaq    (%rax,%rax,6), %r8         /* 7*i    */
    shlq    $3, %r8                    /* 56*i   */
    addq    %rcx, %r8                  /* &Q(i,0) */

    vmovapd %xmm8, %xmm7               /* m = 1.0 */
    leaq    -56(%r8), %r9              /* p = &Q(ii,0), ii = i-1 */
    movl    $3, %r10d                  /* 3 inner iterations */

.Linner:
    /* dp  = Q(ii+1,PRES) - Q(ii-1,PRES) */
    vmovsd  88(%r9), %xmm0
    vsubsd  -24(%r9), %xmm0, %xmm0
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    vmovsd  144(%r9), %xmm1
    vsubsd  -80(%r9), %xmm1, %xmm1

    vandpd  %xmm15, %xmm0, %xmm0       /* ad  = |dp|  */
    vandpd  %xmm15, %xmm1, %xmm1       /* ad2 = |dp2| */

    /* ad2 = (ad2 > 1e-99 ? ad2 : 1e-99) */
    vmaxsd  %xmm9, %xmm1, %xmm1

    vdivsd  %xmm1, %xmm0, %xmm2        /* beta = ad / ad2 */

    /* f = (0.85 - beta) / (0.85 - 0.75) */
    vsubsd  %xmm2, %xmm10, %xmm3
    vdivsd  %xmm11, %xmm3, %xmm3
    vminsd  %xmm8, %xmm3, %xmm3        /* f = f < 1.0 ? f : 1.0 */
    vmaxsd  %xmm14, %xmm3, %xmm3       /* f = f > 0.0 ? f : 0.0 */

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) */
    vmovsd  -48(%r9), %xmm5            /* Q(ii-1,VELX) */
    vcomisd 64(%r9), %xmm5             /* vs Q(ii+1,VELX) */
    jbe     .Lelse                     /* false/unordered -> f = 1.0 */

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    vmovsd  40(%r9), %xmm6
    vmulsd  32(%r9), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm0, %xmm6        /* z */

    /* fz = (0.75 - z) / (0.75 - 0.25) */
    vsubsd  %xmm6, %xmm12, %xmm6
    vmulsd  %xmm13, %xmm6, %xmm6       /* / 0.5 == * 2.0 (exact) */
    vminsd  %xmm8, %xmm6, %xmm6        /* fz = fz < 1.0 ? fz : 1.0 */
    vmaxsd  %xmm6, %xmm3, %xmm3        /* f  = f > fz ? f : fz */
    jmp     .Lhavef

.Lelse:
    vmovapd %xmm8, %xmm3               /* f = 1.0 */

.Lhavef:
    vminsd  %xmm3, %xmm7, %xmm7        /* m = m < f ? m : f */

    addq    $56, %r9
    decl    %r10d
    jnz     .Linner

    vmovsd  %xmm7, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Louter

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_tiny:
    .double 1e-99
.LC_p85:
    .double 0.85
.LC_den1:
    .quad 0x3FB9999999999998          /* exact value of 0.85 - 0.75 */
.LC_p75:
    .double 0.75
.LC_two:
    .double 2.0

    .section .note.GNU-stack,"",@progbits
