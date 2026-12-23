.text
    .p2align 4
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lreturn

    movupd  .LC_abs_mask(%rip), %xmm15
    movsd   .LC_small(%rip), %xmm8
    movsd   .LC_half(%rip), %xmm9
    movsd   .LC_075(%rip), %xmm10
    movsd   .LC_diff(%rip), %xmm11
    movsd   .LC_085(%rip), %xmm12
    movsd   .LC_one(%rip), %xmm13
    xorpd   %xmm14, %xmm14

    xorl    %ecx, %ecx
    leaq    168(%rsi), %r10        /* &q[7*(0+3)] : base of cell i */

.Louter:
    movapd  %xmm13, %xmm7          /* m = 1.0 */
    leaq    -56(%r10), %r9         /* base of cell ii = i-1 */
    movl    $3, %r8d               /* ii = i-1, i, i+1 */

.Linner:
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES); ad = |dp| */
    movsd   88(%r9), %xmm0
    subsd   -24(%r9), %xmm0
    andpd   %xmm15, %xmm0

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES); ad2 = |dp2|, floored at 1e-99 */
    movsd   144(%r9), %xmm1
    subsd   -80(%r9), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm8, %xmm1

    /* beta = ad / max(ad2, 1e-99) */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    movsd   40(%r9), %xmm1
    mulsd   32(%r9), %xmm1
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3

    /* f = (0.85 - beta) / (0.85 - 0.75), clamped to [0,1] */
    movapd  %xmm12, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm13, %xmm4
    maxsd   %xmm14, %xmm4

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) ... */
    movsd   -48(%r9), %xmm5        /* Q(ii-1,VELX) */
    movsd   64(%r9), %xmm6         /* Q(ii+1,VELX) */
    cmpltsd %xmm5, %xmm6
    movmskpd %xmm6, %eax
    testl   $1, %eax
    jne     .Lshock

    movapd  %xmm13, %xmm4          /* f = 1.0 */
    jmp     .Lmerge

.Lshock:
    /* fz = min((0.75 - z) / (0.75 - 0.25), 1); f = max(f, fz) */
    movapd  %xmm10, %xmm5
    subsd   %xmm3, %xmm5
    divsd   %xmm9, %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm5, %xmm4

.Lmerge:
    minsd   %xmm4, %xmm7           /* m = min(m, f) */

    addq    $56, %r9
    subl    $1, %r8d
    jne     .Linner

    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %r10
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Louter

.Lreturn:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.LC_small:
    .double 1.0e-99
.LC_half:
    .quad   0x3fe0000000000000     /* 0.5  = double(0.75)-double(0.25) */
.LC_075:
    .quad   0x3fe8000000000000     /* 0.75 */
.LC_diff:
    .quad   0x3fb9999999999998     /* double(0.85) - double(0.75) */
.LC_085:
    .quad   0x3feb333333333333     /* 0.85 */
.LC_one:
    .quad   0x3ff0000000000000     /* 1.0 */

    .section .note.GNU-stack,"",@progbits
