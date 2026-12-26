    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
/* void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat */
spark_flattening:
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm8                 /* abs mask */
    movsd   .Ltiny(%rip), %xmm9         /* 1e-99 */
    movsd   .L085(%rip), %xmm10         /* 0.85 */
    movapd  %xmm10, %xmm11
    subsd   .L075(%rip), %xmm11         /* 0.85 - 0.75 */
    movsd   .L075(%rip), %xmm12         /* 0.75 */
    movapd  %xmm12, %xmm13
    subsd   .L025(%rip), %xmm13         /* 0.75 - 0.25 */
    movsd   .Lone(%rip), %xmm14         /* 1.0 */
    xorpd   %xmm15, %xmm15              /* 0.0 */

    xorl    %ecx, %ecx                  /* i = 0 */
    leaq    112(%rsi), %r8              /* &cell(i-1) = q + 56*(i+2) */

.Lloop_i:
    movapd  %xmm14, %xmm0               /* m = 1 */
    movq    %r8, %r9                    /* pointer to cell j */
    movl    $3, %r10d

.Lloop_j:
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   88(%r9), %xmm1
    subsd   -24(%r9), %xmm1
    andpd   %xmm8, %xmm1
    /* d2 = |p[j+2] - p[j-2]| */
    movsd   144(%r9), %xmm2
    subsd   -80(%r9), %xmm2
    andpd   %xmm8, %xmm2
    maxsd   %xmm9, %xmm2
    /* beta = d1 / max(d2, tiny) */
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3
    /* f = max(0, min(1, (0.85 - beta)/(0.85-0.75))) */
    movapd  %xmm10, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm14, %xmm4
    maxsd   %xmm15, %xmm4
    /* test u[j+1] < u[j-1] */
    movsd   64(%r9), %xmm5
    ucomisd -48(%r9), %xmm5
    jb      .Lshock
    movapd  %xmm14, %xmm4               /* f = 1 */
    jmp     .Lacc
.Lshock:
    /* z = d1 / (gamma[j] * p[j]) */
    movsd   40(%r9), %xmm6
    mulsd   32(%r9), %xmm6
    movapd  %xmm1, %xmm7
    divsd   %xmm6, %xmm7
    /* g = min(1, (0.75 - z)/(0.75-0.25)) */
    movapd  %xmm12, %xmm6
    subsd   %xmm7, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm14, %xmm6
    maxsd   %xmm6, %xmm4                /* f = max(f, g) */
.Lacc:
    minsd   %xmm4, %xmm0                /* m = min(m, f) */
    addq    $56, %r9
    decl    %r10d
    jnz     .Lloop_j

    movsd   %xmm0, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop_i
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align  8
.Ltiny: .double 1e-99
.L085:  .double 0.85
.L075:  .double 0.75
.L025:  .double 0.25
.Lone:  .double 1.0

    .section .note.GNU-stack,"",@progbits
