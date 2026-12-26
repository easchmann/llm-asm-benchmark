/* spark_flattening.S */
    .text
    .globl  spark_flattening

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* constants */
    xorpd   %xmm14, %xmm14          /* 0.0 */
    movsd   LC0(%rip), %xmm15       /* 1.0 */
    movsd   LC1(%rip), %xmm13       /* 0.85 */
    movsd   LC2(%rip), %xmm12       /* 0.75 */
    movsd   LC3(%rip), %xmm11       /* 0.25 */
    movsd   LC4(%rip), %xmm10       /* 1e-99 */
    movsd   LC5(%rip), %xmm9        /* 0.10 */

    /* External loop: i = 0..n-1 */
    xorl    %r8d, %r8d              /* i = 0 */
    movq    %rdx, %r9               /* flat pointer */
    movq    %rsi, %r10              /* q pointer */
    movq    %rdi, %r11              /* n */

.Louter:
    cmpq    %r11, %r8
    jge     .Ldone

    /* m = 1.0 */
    movsd   %xmm15, %xmm7

    /* ii = i-1 to i+1 */
    leaq    -1(%r8), %rax           /* ii = i-1 */
    leaq    2(%rax), %rcx           /* end: ii = i+1+1 */

.Lii_loop:
    cmpq    %rcx, %rax
    jge     .Lii_done

    /* compute dp = P[ii+1] - P[ii-1] */
    movq    %rax, %rbx
    imulq   $7, %rbx                /* rbx = 7*ii */

    /* Q(ii+1, PRES) at byte offset 256 + 56*ii */
    movsd   256(%r10,%rbx,8), %xmm0
    /* Q(ii-1, PRES) at byte offset 144 + 56*ii */
    movsd   144(%r10,%rbx,8), %xmm1
    subsd   %xmm1, %xmm0             /* dp = P[ii+1] - P[ii-1] */

    /* ad = |dp| */
    movapd  %xmm0, %xmm4
    andpd   .Labs_mask(%rip), %xmm4
    movapd  %xmm4, %xmm5             /* ad */

    /* dp2 = P[ii+2] - P[ii-2] */
    /* Q(ii+2, PRES) at offset 312 */
    movsd   312(%r10,%rbx,8), %xmm0
    /* Q(ii-2, PRES) at offset 88 */
    movsd   88(%r10,%rbx,8), %xmm1
    subsd   %xmm1, %xmm0
    andpd   .Labs_mask(%rip), %xmm0
    movapd  %xmm0, %xmm6             /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movapd  %xmm6, %xmm0
    maxsd   %xmm10, %xmm0            /* max(ad2, 1e-99) - scalar */
    movapd  %xmm5, %xmm1
    divsd   %xmm0, %xmm1             /* beta */

    /* z = ad / (gamma * P) */
    /* Q(ii, GAMC) at offset 208 */
    movsd   208(%r10,%rbx,8), %xmm0
    /* Q(ii, PRES) at offset 200 */
    movsd   200(%r10,%rbx,8), %xmm2
    mulsd   %xmm2, %xmm0             /* gamma * P */
    movapd  %xmm5, %xmm2
    divsd   %xmm0, %xmm2             /* z */

    /* f = (0.85 - beta) / 0.10 */
    movapd  %xmm13, %xmm0
    subsd   %xmm1, %xmm0
    divsd   %xmm9, %xmm0             /* f */

    /* clamp f to [0,1] */
    minpd   %xmm15, %xmm0
    maxpd   %xmm14, %xmm0
    movapd  %xmm0, %xmm8             /* f */

    /* Compare VX(ii+1) and VX(ii-1) */
    /* Q(ii+1, VELX) at offset 232 */
    movsd   232(%r10,%rbx,8), %xmm0
    /* Q(ii-1, VELX) at offset 120 */
    movsd   120(%r10,%rbx,8), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lwith_fz                /* jump if xmm0 < xmm1 */

    /* else: f = 1.0 */
    movsd   %xmm15, %xmm8
    jmp     .Lupdate_m

.Lwith_fz:
    /* compute fz = (0.75 - z) / 0.50 */
    movapd  %xmm12, %xmm0
    subsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    minpd   %xmm15, %xmm0
    maxpd   %xmm14, %xmm0
    maxpd   %xmm0, %xmm8             /* f = max(f, fz) */

.Lupdate_m:
    minpd   %xmm8, %xmm7             /* m = min(m, f) */

    incq    %rax
    jmp     .Lii_loop

.Lii_done:
    movsd   %xmm7, (%r9,%r8,8)      /* flat[i] = m */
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
.align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .text
