/* call-id: 804867 */
/* void spark_flattening(long n, const double *q, double *flat) */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* q */
    movq    %rdx, %r14          /* flat */

    /* constants in xmm registers */
    vmovsd  .Lc085(%rip), %xmm8     /* 0.85 */
    vmovsd  .Lc10(%rip),  %xmm9     /* 10.0  = 1/(0.85-0.75) */
    vmovsd  .Lc075(%rip), %xmm10    /* 0.75 */
    vmovsd  .Lc2(%rip),   %xmm11    /* 2.0   = 1/(0.75-0.25) */
    vmovsd  .Ltiny(%rip), %xmm12    /* 1e-99 */
    vmovsd  .Lcone(%rip), %xmm13    /* 1.0 */
    vxorpd  %xmm14, %xmm14, %xmm14  /* 0.0 */
    vmovsd  .Labsmask(%rip), %xmm15 /* 0x7fff... */

    /*
     * Outer loop over i = 0 .. n-1.
     * Inner: j = i-1, i, i+1.
     *
     * Base pointer for cell k: q + 7*8*(k+3) = q + 56*k + 168.
     * Offsets inside a cell: +8 = x-velocity, +32 = pressure, +40 = gamma.
     */
    xorq    %rbx, %rbx              /* i = 0 */

.Louter:
    /* rbp = byte address of cell (i-1) base = q + 56*(i-1) + 168 = q + 56*i + 112 */
    leaq    (%rbx,%rbx,8), %rax     /* 9*i  -- build 56*i: 56 = 8*7 */
    movq    %rbx, %rax
    shlq    $3, %rax                /* 8*i */
    leaq    (%rax,%rax,8), %rcx     /* dummy, overwritten below */
    movq    %rbx, %rax
    imulq   $56, %rax, %rax         /* 56*i */
    leaq    112(%r13,%rax), %rbp    /* base of cell i-1 */

    /* accumulate minimum in xmm7, start at 1.0 (max possible value) */
    vmovapd %xmm13, %xmm7

    movl    $3, %ecx                /* three j values */

.Linner:
    /*
     * rbp points to cell j base.
     * cell j-1 : rbp - 56
     * cell j+1 : rbp + 56
     * cell j-2 : rbp - 112
     * cell j+2 : rbp + 112
     */

    /* u[j+1] < u[j-1] ? */
    vmovsd  56+8(%rbp), %xmm0       /* u[j+1] */
    vmovsd  -56+8(%rbp), %xmm1      /* u[j-1] */
    vcomisd %xmm1, %xmm0            /* compare u[j+1] with u[j-1] */
    jae     .Lnext_j                /* not less (or unordered) -> value is 1.0, no change */

    /* d = |p[j+1] - p[j-1]| */
    vmovsd  56+32(%rbp), %xmm0      /* p[j+1] */
    vsubsd  -56+32(%rbp), %xmm0, %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    /* d */

    /* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
    vmovsd  112+32(%rbp), %xmm1     /* p[j+2] */
    vsubsd  -112+32(%rbp), %xmm1, %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vmaxsd  %xmm12, %xmm1, %xmm1

    /* beta = d / denom */
    vdivsd  %xmm1, %xmm0, %xmm2     /* beta */

    /* z = d / (gamma[j] * p[j]) */
    vmovsd  40(%rbp), %xmm3         /* gamma[j] */
    vmulsd  32(%rbp), %xmm3, %xmm3  /* gamma*p */
    vdivsd  %xmm3, %xmm0, %xmm3     /* z */

    /* a = clamp01((0.85 - beta) * 10) */
    vsubsd  %xmm2, %xmm8, %xmm4
    vmulsd  %xmm9, %xmm4, %xmm4
    vmaxsd  %xmm14, %xmm4, %xmm4    /* >= 0 */
    vminsd  %xmm13, %xmm4, %xmm4    /* <= 1 */

    /* b = min((0.75 - z) * 2, 1) */
    vsubsd  %xmm3, %xmm10, %xmm5
    vmulsd  %xmm11, %xmm5, %xmm5
    vminsd  %xmm13, %xmm5, %xmm5

    /* val = max(a, b) */
    vmaxsd  %xmm5, %xmm4, %xmm4

    /* running min */
    vminsd  %xmm4, %xmm7, %xmm7

.Lnext_j:
    addq    $56, %rbp               /* advance to next j */
    decl    %ecx
    jnz     .Linner

    vmovsd  %xmm7, (%r14,%rbx,8)
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Lc085:    .double 0.85
.Lc075:    .double 0.75
.Lc10:     .double 10.0
.Lc2:      .double 2.0
.Lcone:    .double 1.0
.Ltiny:    .double 1e-99
.Labsmask: .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
