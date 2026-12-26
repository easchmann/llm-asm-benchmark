/*
 * spark_flattening
 *
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * x86-64 GNU as, AT&T syntax, System V ABI.  SSE2 only (no AVX-512),
 * no calls to any other function.
 *
 * q holds the n+6 cells numbered -3 .. n+2, 7 doubles per cell in the order
 *   DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE
 * with  Q(i,v) = q[7*(i+3)+v].
 *
 * Byte address of cell i in q:   C(i) = q + 168 + 56*i
 * Hence:                         Q(i,v) = C(i) + 8*v
 *
 * Sliding window:  flat[i] = min( f(i-1), f(i), f(i+1) )
 * where f(ii) only depends on cells ii-2 .. ii+2.  So f() is computed
 * only n+1 times (rolling the window) instead of 3n times.
 */

/* -------------------------------------------------------------------------
 * COMPUTE_F : f(ii) for the cell whose base address C(ii) is in %rax.
 * Result in %xmm5.  Clobbers %xmm0..%xmm7 and the flags.
 * Requires: %xmm12 = 0.85 - 0.75, %xmm14 = +0.0, %xmm15 = sign-clear mask.
 * ------------------------------------------------------------------------- */
        .macro COMPUTE_F

        /* dp  = P(ii+1) - P(ii-1) ,  dp2 = P(ii+2) - P(ii-2) */
        movsd   88(%rax), %xmm0          /* Q(ii+1, PRES)  = C+56+32  */
        subsd  -24(%rax), %xmm0          /* Q(ii-1, PRES)  = C-56+32  */
        movsd  144(%rax), %xmm1          /* Q(ii+2, PRES)  = C+112+32 */
        subsd  -80(%rax), %xmm1          /* Q(ii-2, PRES)  = C-112+32 */
        andpd   %xmm15, %xmm0            /* ad  = |dp|                */
        andpd   %xmm15, %xmm1            /* ad2 = |dp2|               */
        movapd  %xmm0, %xmm2             /* save ad for z             */

        /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
        movsd   .Lk_tiny(%rip), %xmm3
        ucomisd %xmm3, %xmm1             /* ad2 ? 1e-99               */
        jbe     .Lf_den\@                /* not (ad2 > 1e-99)         */
        movapd  %xmm1, %xmm3
.Lf_den\@:
        divsd   %xmm3, %xmm0             /* beta                      */

        /* z = ad / (GAMC(ii) * PRES(ii)) */
        movsd   40(%rax), %xmm4          /* GAMC(ii)                  */
        mulsd   32(%rax), %xmm4          /* GAMC(ii) * PRES(ii)       */
        divsd   %xmm4, %xmm2             /* z                         */

        /* f = (0.85 - beta) / (0.85 - 0.75) */
        movsd   .Lk_85(%rip), %xmm5
        subsd   %xmm0, %xmm5
        divsd   %xmm12, %xmm5

        /* f = f < 1.0 ? f : 1.0   (NaN => 1.0) */
        ucomisd .Lk_one(%rip), %xmm5
        jp      .Lf_s1\@
        jb      .Lf_k1\@
.Lf_s1\@:
        movsd   .Lk_one(%rip), %xmm5
.Lf_k1\@:

        /* f = f > 0.0 ? f : 0.0   (NaN => 0.0) */
        ucomisd %xmm14, %xmm5
        jp      .Lf_s2\@
        ja      .Lf_k2\@
.Lf_s2\@:
        xorpd   %xmm5, %xmm5
.Lf_k2\@:

        /* if (!(Q(ii+1,VELX) < Q(ii-1,VELX)))  f = 1.0 */
        movsd  -48(%rax), %xmm6          /* Q(ii-1, VELX)             */
        movsd   64(%rax), %xmm7          /* Q(ii+1, VELX)             */
        ucomisd %xmm7, %xmm6             /* Q(ii-1) ? Q(ii+1)         */
        jna     .Lf_one\@                /* not (Q(ii-1) > Q(ii+1))   */

        /* fz = clamp((0.75 - z) / 0.5, 0, 1);  f = max(f, fz) */
        movsd   .Lk_75(%rip), %xmm4
        subsd   %xmm2, %xmm4             /* 0.75 - z                  */
        divsd   .Lk_half(%rip), %xmm4    /* / (0.75 - 0.25)           */

        ucomisd .Lk_one(%rip), %xmm4
        jp      .Lf_s3\@
        jb      .Lf_k3\@
.Lf_s3\@:
        movsd   .Lk_one(%rip), %xmm4
.Lf_k3\@:

        ucomisd %xmm14, %xmm4
        jp      .Lf_s4\@
        ja      .Lf_k4\@
.Lf_s4\@:
        xorpd   %xmm4, %xmm4
.Lf_k4\@:
        maxsd   %xmm4, %xmm5             /* both operands are finite  */
        jmp     .Lf_d\@

.Lf_one\@:
        movsd   .Lk_one(%rip), %xmm5     /* f = 1.0                   */
.Lf_d\@:
        .endm


        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r12               /* loop counter n            */
        movq    %rdx, %r13               /* flat write pointer        */
        leaq    168(%rsi), %rbx          /* C(0)                      */

        xorpd   %xmm14, %xmm14           /* +0.0                      */
        movsd   .Lk_abs(%rip), %xmm15    /* 0x7ffffff... (abs mask)   */
        movsd   .Lk_85(%rip), %xmm12
        subsd   .Lk_75(%rip), %xmm12     /* 0.85 - 0.75 (IEEE double) */

        /* f(-1) : base C(-1) = C(0) - 56 */
        leaq    -56(%rbx), %rax
        COMPUTE_F
        movapd  %xmm5, %xmm10            /* f(i-1)                    */

        /* f(0) */
        movq    %rbx, %rax
        COMPUTE_F
        movapd  %xmm5, %xmm11            /* f(i)                      */

        testq   %r12, %r12
        jle     .Ldone

        leaq    56(%rbx), %r14           /* C(1) for i = 0            */

.Lloop:
        movq    %r14, %rax
        COMPUTE_F                        /* f(i+1) in %xmm5           */

        /* m = min(f(i-1), f(i), f(i+1)) */
        movapd  %xmm10, %xmm8
        minsd   %xmm11, %xmm8
        minsd   %xmm5, %xmm8
        movsd   %xmm8, (%r13)
        addq    $8, %r13

        /* roll the window */
        movapd  %xmm11, %xmm10
        movapd  %xmm5, %xmm11

        addq    $56, %r14                /* C(i+2) for next i         */
        decq    %r12
        jnz     .Lloop

.Ldone:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spark_flattening, .-spark_flattening


        .section .rodata
        .p2align 3
.Lk_one:   .double 1.0
.Lk_85:    .double 0.85
.Lk_75:    .double 0.75
.Lk_half:  .double 0.5
.Lk_tiny:  .double 1e-99
.Lk_abs:   .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
