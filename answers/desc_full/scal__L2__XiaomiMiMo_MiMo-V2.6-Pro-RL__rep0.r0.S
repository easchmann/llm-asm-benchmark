/*  void scal(long n, double a, double *x);
 *
 *  Computes  x[i] = a * x[i]  for i = 0 .. n-1   (in place)
 *
 *  System V AMD64 ABI inputs:
 *      %rdi  = n   (long,  n >= 1)
 *      %xmm0 = a   (double)
 *      %rdx  = x   (double *)
 *
 *  Uses AVX2 (256-bit) when the CPU and the OS support it, otherwise
 *  falls back to a plain SSE2 implementation.  All accesses are
 *  unaligned-safe and no element past x[n-1] is ever touched.
 */

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        pushq   %rbx                    /* CPUID clobbers %rbx           */
        movq    %rdx, %r8               /* x survives CPUID              */

        /* ---------- runtime feature detection ---------- */
        xorl    %eax, %eax
        cpuid                           /* %eax = highest basic leaf     */
        cmpl    $7, %eax
        jl      .Lsse2                  /* no leaf 7 info -> no AVX2     */

        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $((1 << 27) | (1 << 28)), %eax   /* OSXSAVE | AVX       */
        cmpl    $((1 << 27) | (1 << 28)), %eax
        jne     .Lsse2

        xorl    %ecx, %ecx
        xgetbv                          /* %eax = XCR0                   */
        andl    $6, %eax                /* XMM (bit1) and YMM (bit2)     */
        cmpl    $6, %eax
        jne     .Lsse2

        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 5), %ebx         /* AVX2 present?                 */
        je      .Lsse2

        /* ================= AVX2 path ================= */
        vbroadcastsd %xmm0, %ymm1       /* a replicated 4 times          */
        movq    %r8, %rdx
        cmpq    $8, %rdi
        jl      .Lavx2_lt8

        .p2align 4
.Lavx2_loop8:
        vmovupd  (%rdx), %ymm2
        vmovupd  32(%rdx), %ymm3
        vmulpd   %ymm1, %ymm2, %ymm2
        vmulpd   %ymm1, %ymm3, %ymm3
        vmovupd  %ymm2,  (%rdx)
        vmovupd  %ymm3,  32(%rdx)
        addq     $64, %rdx
        subq     $8, %rdi
        cmpq     $8, %rdi
        jge      .Lavx2_loop8

.Lavx2_lt8:
        cmpq     $4, %rdi
        jl       .Lavx2_lt4
        vmovupd  (%rdx), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        addq     $32, %rdx
        subq     $4, %rdi

.Lavx2_lt4:
        cmpq     $2, %rdi
        jl       .Lavx2_scalar
        vmovupd  (%rdx), %xmm2
        vmulpd   %xmm1, %xmm2, %xmm2
        vmovupd  %xmm2, (%rdx)
        addq     $16, %rdx
        subq     $2, %rdi

.Lavx2_scalar:
        testq    %rdi, %rdi
        jle      .Lavx2_done
        vmovsd   (%rdx), %xmm2
        vmulsd   %xmm0, %xmm2, %xmm2     /* %xmm0 still holds original a */
        vmovsd   %xmm2, (%rdx)

.Lavx2_done:
        vzeroupper                      /* avoid dirty-upper-lane penalty */
        popq    %rbx
        ret

        /* ================= SSE2 path ================== */
.Lsse2:
        movapd   %xmm0, %xmm1
        unpcklpd %xmm1, %xmm1           /* xmm1 = {a, a}                 */
        movq     %r8, %rdx
        cmpq     $4, %rdi
        jl       .Lsse2_lt4

        .p2align 4
.Lsse2_loop4:
        movupd   (%rdx), %xmm2
        movupd   16(%rdx), %xmm3
        mulpd    %xmm1, %xmm2
        mulpd    %xmm1, %xmm3
        movupd   %xmm2, (%rdx)
        movupd   %xmm3, 16(%rdx)
        addq     $32, %rdx
        subq     $4, %rdi
        cmpq     $4, %rdi
        jge      .Lsse2_loop4

.Lsse2_lt4:
        cmpq     $2, %rdi
        jl       .Lsse2_scalar
        movupd   (%rdx), %xmm2
        mulpd    %xmm1, %xmm2
        movupd   %xmm2, (%rdx)
        addq     $16, %rdx
        subq     $2, %rdi

.Lsse2_scalar:
        testq    %rdi, %rdi
        jle      .Lsse2_done
        movsd    (%rdx), %xmm2
        mulsd    %xmm0, %xmm2            /* %xmm0 still holds original a */
        movsd    %xmm2, (%rdx)

.Lsse2_done:
        popq     %rbx
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
