/* spark_flattening - x86-64 AT&T syntax, SysV ABI
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i (range -3..n+2) occupies 7 doubles at offset 7*(i+3):
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 int energy/vol
 *
 * For each i in 0..n-1, compute flat[i] as described, using helper
 * per-cell "f(j)" function computed for j = i-1, i, i+1, and taking the min.
 */

    .text
    .globl spark_flattening
    .type spark_flattening,@function

spark_flattening:
    /* args: rdi=n, rsi=q, rdx=flat */
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r8          /* n */
    movq    %rsi, %r9          /* q base */
    movq    %rdx, %r10         /* flat base */

    xorq    %rcx, %rcx         /* i = 0 */

    /* constants */
    movsd   .LC_085(%rip), %xmm8     /* 0.85 */
    movsd   .LC_075(%rip), %xmm9     /* 0.75 */
    movsd   .LC_025(%rip), %xmm10    /* 0.25 */
    movsd   .LC_tiny(%rip), %xmm11   /* 1e-99 */
    movsd   .LC_zero(%rip), %xmm12   /* 0.0 */
    movsd   .LC_one(%rip), %xmm13    /* 1.0 */
    movsd   .LC_den1(%rip), %xmm14   /* 0.85-0.75 = 0.10 */
    movsd   .LC_den2(%rip), %xmm15   /* 0.75-0.25 = 0.50 */

.Lloop_i:
    /* m = 1.0 */
    movsd   %xmm13, %xmm0      /* m in xmm0 */

    /* j = i-1 */
    movq    %rcx, %rax
    decq    %rax
    call    .Lf_of_j
    minsd   %xmm1, %xmm0

    /* j = i */
    movq    %rcx, %rax
    call    .Lf_of_j
    minsd   %xmm1, %xmm0

    /* j = i+1 */
    movq    %rcx, %rax
    incq    %rax
    call    .Lf_of_j
    minsd   %xmm1, %xmm0

    movsd   %xmm0, (%r10, %rcx, 8)

    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lloop_i

.Ldone:
    ret

/* ---------------------------------------------------------------
 * .Lf_of_j: computes f for cell index j (in rax, signed long),
 * returns result in xmm1.
 * Preserves: rcx, r8, r9, r10, xmm0, xmm8..xmm15
 * Clobbers: rax, rdx, rsi(no), xmm1-xmm7, r11
 * Uses q base in r9.
 * cell index k -> byte offset = 7*(k+3)*8 = 56*(k+3) = 56*k + 168
 * field offsets (in doubles, *8 for bytes):
 *   pressure: field 4 -> +32 bytes
 *   x-vel:    field 1 -> +8 bytes
 *   gamma:    field 5 -> +40 bytes
 * --------------------------------------------------------------- */
.Lf_of_j:
    /* compute addr of cell (j) pressure etc. base = r9 + 56*j + 168 */
    movq    %rax, %r11
    imulq   $56, %r11, %r11
    addq    %r9, %r11
    addq    $168, %r11         /* r11 = &q[7*(j+3)]  (cell j base) */

    /* p[j+1], p[j-1] -> offset +56 (next cell) and -56 (prev cell), +32 for pressure field */
    movsd   32(%r11,%rax,0), %xmm2   /* placeholder, will fix below */

    /* Instead of indexing via rax (which holds j, wrong for addressing),
       just use explicit offsets relative to r11 (cell j base). */
    movsd   32+56(%r11), %xmm2   /* p[j+1] */
    movsd   32-56(%r11), %xmm3   /* p[j-1] */
    movsd   32+112(%r11), %xmm4  /* p[j+2] */
    movsd   32-112(%r11), %xmm5  /* p[j-2] */

    /* d1 = |p[j+1]-p[j-1]| */
    subsd   %xmm3, %xmm2
    andpd   .LC_absmask(%rip), %xmm2   /* xmm2 = d1 */

    /* d2 = |p[j+2]-p[j-2]| */
    subsd   %xmm5, %xmm4
    andpd   .LC_absmask(%rip), %xmm4   /* xmm4 = d2 */

    /* max(d2, 1e-99) */
    maxsd   %xmm11, %xmm4              /* xmm4 = max(d2,tiny) */

    /* beta = d1 / max(d2,tiny) */
    movsd   %xmm2, %xmm6                /* save d1 */
    divsd   %xmm4, %xmm6                /* xmm6 = beta */

    /* gamma[j]*p[j] */
    movsd   32(%r11), %xmm3     /* p[j] */
    movsd   40(%r11), %xmm4     /* gamma[j] */
    mulsd   %xmm3, %xmm4        /* xmm4 = gamma[j]*p[j] */

    /* z = d1 / (gamma[j]*p[j]) */
    movsd   %xmm2, %xmm7
    divsd   %xmm4, %xmm7        /* xmm7 = z */

    /* f1 = clamp((0.85-beta)/0.10, 0, 1) */
    movsd   %xmm8, %xmm2         /* 0.85 */
    subsd   %xmm6, %xmm2         /* 0.85 - beta */
    divsd   %xmm14, %xmm2        /* /0.10 */
    maxsd   %xmm12, %xmm2        /* max(.,0) */
    minsd   %xmm13, %xmm2        /* min(.,1) -> xmm2 = f1 */

    /* u[j+1] vs u[j-1] : field 1, offset +8 */
    movsd   8+56(%r11), %xmm3    /* u[j+1] */
    movsd   8-56(%r11), %xmm4    /* u[j-1] */
    comisd  %xmm4, %xmm3
    jb      .Lf_branch_lt
    /* else: f = 1 */
    movsd   %xmm13, %xmm1
    jmp     .Lf_done
.Lf_branch_lt:
    /* f2 = clamp((0.75-z)/0.50, 0, 1) */
    movsd   %xmm9, %xmm5          /* 0.75 */
    subsd   %xmm7, %xmm5          /* 0.75 - z */
    divsd   %xmm15, %xmm5         /* /0.50 */
    maxsd   %xmm12, %xmm5         /* max(.,0) */
    minsd   %xmm13, %xmm5         /* min(.,1) -> xmm5 = f2 */
    /* f = max(f1, f2) */
    movsd   %xmm2, %xmm1
    maxsd   %xmm5, %xmm1
.Lf_done:
    ret

    .size spark_flattening,.-spark_flattening

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x0

    .align 8
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_025:
    .double 0.25
.LC_tiny:
    .double 1e-99
.LC_zero:
    .double 0.0
.LC_one:
    .double 1.0
.LC_den1:
    .double 0.10
.LC_den2:
    .double 0.50
