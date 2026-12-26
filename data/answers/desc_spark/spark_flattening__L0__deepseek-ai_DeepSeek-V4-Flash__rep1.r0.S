/* spark_flattening.S */
    .text
    .globl  spark_flattening

/* 
   void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
*/

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* constants we need in registers */
    xorpd   %xmm14, %xmm14          /* 0.0 */
    movsd   LC0(%rip), %xmm15       /* 1.0 */
    movsd   LC1(%rip), %xmm13       /* 0.85 */
    movsd   LC2(%rip), %xmm12       /* 0.75 */
    movsd   LC3(%rip), %xmm11       /* 0.25 */
    movsd   LC4(%rip), %xmm10       /* 1e-99 */
    movsd   LC5(%rip), %xmm9        /* 0.85 - 0.75 = 0.10 */

    /* External loop: i = 0..n-1 */
    xorl    %r8d, %r8d              /* i = 0 (r8) */
    movq    %rdx, %r9               /* flat pointer */
    movq    %rsi, %r10              /* q pointer */
    movq    %rdi, %r11              /* n */

.Louter:
    cmpq    %r11, %r8
    jge     .Ldone

    /* initialize m = 1.0 */
    movsd   %xmm15, %xmm7           /* m = 1.0 */

    /* ii loop: ii = i-1 .. i+1 */
    leaq    -1(%r8), %rax           /* ii = i-1 */
    leaq    2(%rax), %rcx           /* loop end: ii = i+1+1 */

.Lii_loop:
    cmpq    %rcx, %rax
    jge     .Lii_done

    /* compute dp = P[ii+1] - P[ii-1] */
    /* cell index offsets: q[7*(idx+3)+PRES], PRES=4 */
    /* ii+1 => (ii+4)*7 + 4 = 7*ii + 28 + 4 = 7*ii + 32 */
    /* ii-1 => (ii+2)*7 + 4 = 7*ii + 14 + 4 = 7*ii + 18 */
    movq    %rax, %rbx
    imulq   $7, %rbx
    movsd   32(%r10,%rbx,8), %xmm0   /* Q(ii+1, PRES) */
    movsd   18(%r10,%rbx,8), %xmm1   /* Q(ii-1, PRES) */
    subsd   %xmm1, %xmm0             /* dp = ... */
    movapd  %xmm0, %xmm4             /* copy dp */
    andpd   .Labs_mask(%rip), %xmm4  /* |dp| -> ad */
    movsd   %xmm4, %xmm5             /* ad */

    /* dp2 = P[ii+2] - P[ii-2] */
    /* ii+2 => (ii+5)*7+4 = 7*ii+35+4 = 7*ii+39 */
    /* ii-2 => (ii+1)*7+4 = 7*ii+7+4  = 7*ii+11 */
    movsd   39(%r10,%rbx,8), %xmm0
    movsd   11(%r10,%rbx,8), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0  /* |dp2| -> ad2 */
    movapd  %xmm0, %xmm6

    /* beta = ad / max(ad2, 1e-99) */
    movapd  %xmm6, %xmm0
    maxsd   %xmm10, %xmm0            /* max(ad2, 1e-99) */
    movapd  %xmm5, %xmm1
    divsd   %xmm0, %xmm1             /* beta */

    /* z = ad / (gamma * P) */
    /* gamma at cell ii: Q(ii, GAMC) = index 5 */
    /* GAMC offset: (ii+3)*7+5 = 7*ii+21+5 = 7*ii+26 */
    movsd   26(%r10,%rbx,8), %xmm0   /* gamma */
    movsd   32(%r10,%rbx,8), %xmm2   /* P(ii) */
    mulsd   %xmm2, %xmm0             /* gamma*P */
    movapd  %xmm5, %xmm2
    divsd   %xmm0, %xmm2             /* z */

    /* f = (0.85 - beta) / (0.85 - 0.75) */
    movapd  %xmm13, %xmm0
    subsd   %xmm1, %xmm0             /* 0.85 - beta */
    divsd   %xmm9, %xmm0             /* f (unclamped) */
    minpd   %xmm15, %xmm0            /* clamp upper to 1.0 */
    maxpd   %xmm14, %xmm0            /* clamp lower to 0.0 */
    movapd  %xmm0, %xmm8             /* f */

    /* if VX(ii+1) < VX(ii-1) */
    /* VELX = 1, offsets: ii+1 => (ii+4)*7+1 = 7*ii+28+1 = 7*ii+29 */
    /* ii-1 => (ii+2)*7+1 = 7*ii+14+1 = 7*ii+15 */
    movsd   29(%r10,%rbx,8), %xmm0
    movsd   15(%r10,%rbx,8), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lno_fz

    /* compute fz = (0.75 - z) / (0.75 - 0.25) */
    movapd  %xmm12, %xmm0
    subsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0            /* denominator 0.5 */
    minpd   %xmm15, %xmm0
    maxpd   %xmm14, %xmm0
    /* f = max(f, fz) */
    maxpd   %xmm0, %xmm8
    jmp     .Lupdate_m

.Lno_fz:
    movsd   %xmm15, %xmm8            /* f = 1.0 */

.Lupdate_m:
    /* m = min(m, f) */
    minpd   %xmm8, %xmm7

    /* next ii */
    incq    %rax
    jmp     .Lii_loop

.Lii_done:
    /* flat[i] = m */
    movsd   %xmm7, (%r9,%r8,8)
    incq    %r8
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
LC0: .double 1.0
LC1: .double 0.85
LC2: .double 0.75
LC3: .double 0.25
LC4: .double 1e-99
LC5: .double 0.10
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0
    .quad 0
    .quad 0
    .text
