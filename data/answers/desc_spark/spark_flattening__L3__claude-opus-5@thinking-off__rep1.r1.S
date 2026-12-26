/* spark_flattening: PPM flattening coefficient
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2
 *   value v of cell i  ->  q[7*(i+3)+v]
 *   v: 0=rho 1=vx 2=vy 3=vz 4=p 5=gamma 6=eint
 *
 * flat[i] = min over j in {i-1,i,i+1} of f(j)
 */

/* ---- constants (read-only) ---- */
    .section .rodata
    .align 8
.LC_tiny:      .quad 0x2B2BFF2EE48E0530   /* 1e-99                    */
.LC_one:       .double 1.0
.LC_0_85:      .double 0.85
.LC_inv0_10:   .double 10.0               /* 1/(0.85-0.75)            */
.LC_0_75:      .double 0.75
.LC_inv0_50:   .double 2.0                /* 1/(0.75-0.25)            */

    .align 16
.LC_signmask:  .quad 0x7FFFFFFFFFFFFFFF   /* abs mask                 */
               .quad 0x7FFFFFFFFFFFFFFF

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    .cfi_startproc

    /* n >= 1 guaranteed, but be safe */
    testq   %rdi, %rdi
    jle     .Ldone

    /* Load constants into registers that survive the loop. */
    vmovsd  .LC_tiny(%rip),    %xmm8     /* 1e-99     */
    vmovsd  .LC_one(%rip),     %xmm9     /* 1.0       */
    vmovsd  .LC_0_85(%rip),    %xmm10    /* 0.85      */
    vmovsd  .LC_inv0_10(%rip), %xmm11    /* 10.0      */
    vmovsd  .LC_0_75(%rip),    %xmm12    /* 0.75      */
    vmovsd  .LC_inv0_50(%rip), %xmm13    /* 2.0       */
    vmovupd .LC_signmask(%rip),%xmm14    /* abs mask (unaligned load) */
    vxorpd  %xmm15, %xmm15, %xmm15       /* 0.0       */

    /* Base pointer for cell 0: q + 7*3*8 = q + 168 bytes. */
    leaq    168(%rsi), %rcx              /* rcx -> &cell0 */

    xorq    %rax, %rax                   /* i = 0 */

/* -------------------------------------------------------------------
 * Outer loop over i.  r8 = address of cell i
 * ------------------------------------------------------------------- */
.Louter:
    movq    %rax, %r8
    imulq   $56, %r8, %r8
    addq    %rcx, %r8                    /* r8 -> &cell i */

    /* running minimum := 1.0 (an upper bound; every f(j) <= 1) */
    vmovapd %xmm9, %xmm7                 /* acc = 1.0 */

    /* r9 walks j = i-1, i, i+1 ; start at cell i-1 */
    leaq    -56(%r8), %r9
    movl    $3, %r10d                    /* 3 iterations */

/* -------------------------------------------------------------------
 * Inner loop over j.  r9 -> &cell j
 *   cell j-2 : -112(%r9)    cell j-1 : -56(%r9)
 *   cell j   :    0(%r9)    cell j+1 :  56(%r9)
 *   cell j+2 : 112(%r9)
 *   field offsets: vx = +8, p = +32, gamma = +40
 *
 *   Address range touched for i in [0,n-1], j in [i-1,i+1]:
 *     lowest  cell index: (0-1)-2 = -3     (guard, valid)
 *     highest cell index: (n-1+1)+2 = n+2  (guard, valid)
 * ------------------------------------------------------------------- */
.Linner:
    /* d = |p[j+1] - p[j-1]| */
    vmovsd  88(%r9), %xmm0               /*  56+32: p[j+1] */
    vsubsd  -24(%r9), %xmm0, %xmm0       /* -56+32: p[j-1] */
    vandpd  %xmm14, %xmm0, %xmm0         /* d */

    /* vx[j+1] < vx[j-1] ? */
    vmovsd  64(%r9), %xmm1               /*  56+8: vx[j+1] */
    vcomisd -48(%r9), %xmm1              /* -56+8: vx[j-1] */
    jae     .Lnext_j                     /* not less (or unordered) -> f(j)=1 */

    /* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
    vmovsd  144(%r9), %xmm2              /*  112+32: p[j+2] */
    vsubsd  -80(%r9), %xmm2, %xmm2       /* -112+32: p[j-2] */
    vandpd  %xmm14, %xmm2, %xmm2
    vmaxsd  %xmm8, %xmm2, %xmm2          /* >= 1e-99 */

    /* beta = d / denom ; term1 = clamp01((0.85 - beta)*10) */
    vdivsd  %xmm2, %xmm0, %xmm3          /* beta */
    vsubsd  %xmm3, %xmm10, %xmm3         /* 0.85 - beta */
    vmulsd  %xmm11, %xmm3, %xmm3         /* * 10 */
    vmaxsd  %xmm15, %xmm3, %xmm3         /* max(.,0) */
    vminsd  %xmm9, %xmm3, %xmm3          /* min(.,1) */

    /* z = d / (gamma[j] * p[j]) ; term2 = min((0.75 - z)*2, 1) */
    vmovsd  40(%r9), %xmm4               /* gamma[j] */
    vmulsd  32(%r9), %xmm4, %xmm4        /* * p[j]   */
    vdivsd  %xmm4, %xmm0, %xmm4          /* z */
    vsubsd  %xmm4, %xmm12, %xmm4         /* 0.75 - z */
    vmulsd  %xmm13, %xmm4, %xmm4         /* * 2 */
    vminsd  %xmm9, %xmm4, %xmm4          /* min(.,1) */

    /* f(j) = max(term1, term2) */
    vmaxsd  %xmm4, %xmm3, %xmm3

    /* acc = min(acc, f(j)) */
    vminsd  %xmm3, %xmm7, %xmm7

.Lnext_j:
    addq    $56, %r9                     /* j++ */
    decl    %r10d
    jnz     .Linner

    /* store flat[i] */
    vmovsd  %xmm7, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Louter

.Ldone:
    ret
    .cfi_endproc
    .size   spark_flattening, .-spark_flattening

    .section .note.GNU-stack,"",@progbits
