/* spark_flattening: x86-64 SysV, AT&T syntax, SSE2 only */

.section .rodata
.align 8
abs_mask: .quad 0x7fffffffffffffff
c_one:    .double 1.0
c_zero:   .double 0.0
c_eps:    .double 1e-99
c_085:    .double 0.85
c_075:    .double 0.75
c_ten:    .double 10.0   /* 1 / 0.10 */
c_two:    .double 2.0    /* 1 / 0.50 */

.text

/*
 * Computes f for cell j = i + offset/56 and folds it into the running
 * minimum m held in %xmm0.
 * %r9  = pointer to base (density field) of cell i
 * %r10 = scratch, becomes pointer to base of cell j
 */
.macro COMPUTE_F offset
    leaq    \offset(%r9), %r10

    movsd   88(%r10), %xmm1          /* p[j+1] */
    movsd   -24(%r10), %xmm2         /* p[j-1] */
    subsd   %xmm2, %xmm1             /* xmm1 = p[j+1]-p[j-1] */
    movsd   abs_mask(%rip), %xmm9
    andpd   %xmm9, %xmm1             /* xmm1 = d1 = |p[j+1]-p[j-1]| */

    movsd   144(%r10), %xmm3         /* p[j+2] */
    movsd   -80(%r10), %xmm4         /* p[j-2] */
    subsd   %xmm4, %xmm3
    andpd   %xmm9, %xmm3             /* |p[j+2]-p[j-2]| */
    movsd   c_eps(%rip), %xmm5
    maxsd   %xmm5, %xmm3             /* xmm3 = d2 = max(|..|, 1e-99) */

    movsd   %xmm1, %xmm6
    divsd   %xmm3, %xmm6             /* xmm6 = beta = d1/d2 */
    movsd   c_085(%rip), %xmm7
    subsd   %xmm6, %xmm7             /* 0.85 - beta */
    mulsd   c_ten(%rip), %xmm7       /* /0.10 */
    movsd   c_zero(%rip), %xmm8
    maxsd   %xmm8, %xmm7
    movsd   c_one(%rip), %xmm8
    minsd   %xmm8, %xmm7             /* xmm7 = f = clamp(.., 0, 1) */

    movsd   32(%r10), %xmm2          /* p[j] */
    movsd   40(%r10), %xmm4          /* gamma[j] */
    mulsd   %xmm2, %xmm4             /* gamma[j]*p[j] */
    movsd   %xmm1, %xmm6             /* d1 */
    divsd   %xmm4, %xmm6             /* xmm6 = z */

    movsd   64(%r10), %xmm2          /* u[j+1] */
    movsd   -48(%r10), %xmm4         /* u[j-1] */
    comisd  %xmm4, %xmm2             /* CF=1 if u[j+1] < u[j-1] */
    jb      .Lless\@
    movsd   c_one(%rip), %xmm7       /* else branch: f = 1.0 */
    jmp     .Lendf\@
.Lless\@:
    movsd   c_075(%rip), %xmm5
    subsd   %xmm6, %xmm5             /* 0.75 - z */
    mulsd   c_two(%rip), %xmm5       /* /0.50 */
    movsd   c_one(%rip), %xmm8
    minsd   %xmm8, %xmm5             /* min(1, ..) */
    maxsd   %xmm5, %xmm7             /* f = max(f, ..) */
.Lendf\@:
    minsd   %xmm7, %xmm0             /* m = min(m, f) */
.endm

.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    168(%rsi), %rax          /* p0 = q + 56*3 : base of cell 0 */
    xorq    %rcx, %rcx               /* i = 0 */

.Lloop_i:
    movq    %rcx, %r9
    imulq   $56, %r9
    addq    %rax, %r9                /* r9 = pi = base of cell i */

    movsd   c_one(%rip), %xmm0       /* m = 1.0 */

    COMPUTE_F -56                    /* j = i-1 */
    COMPUTE_F 0                      /* j = i   */
    COMPUTE_F 56                     /* j = i+1 */

    movsd   %xmm0, (%rdx)
    addq    $8, %rdx

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop_i

.Ldone:
    ret

.size spark_flattening, .-spark_flattening
