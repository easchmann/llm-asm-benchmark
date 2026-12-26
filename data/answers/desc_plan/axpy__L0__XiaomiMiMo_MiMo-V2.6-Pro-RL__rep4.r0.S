/* axpy: y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 * System V AMD64 calling convention:
 *   %rdi  = n   (long, >= 1)
 *   %xmm0 = a   (double)
 *   %rsi  = x   (const double *)
 *   %rdx  = y   (double *, read/write)
 *
 * x and y do not overlap, so a single forward sweep is sufficient.
 *
 * Loop structure: 4-wide AVX loop -> at most one 128-bit (2-wide) step ->
 * at most one scalar step.  %rdi is kept as "number of elements still to
 * process"; %rsi / %rdx always point at the first unprocessed element, so
 * every load/store is a zero-displacement access.
 */

        .text
        .globl  axpy
        .type   axpy,@function
        .p2align 4
axpy:
        /* Broadcast a into a 4-lane vector constant: %ymm1 = (a,a,a,a).
           %xmm0 keeps the scalar a for the tail stages. */
        vbroadcastsd    %xmm0, %ymm1

        /* ---- Stage A: 4-wide AVX loop, exactly floor(n/4) iterations ---- */
        cmpq            $4, %rdi
        jb              .Ltail

        .p2align 4
.Lvloop:
        vmovupd         (%rsi), %ymm2       /* %ymm2 = x[i..i+3]            */
        vmulpd          %ymm1, %ymm2, %ymm2 /* %ymm2 = a * x[i..i+3]        */
        vaddpd          (%rdx), %ymm2, %ymm3/* %ymm3 = a*x[i..] + y[i..]    */
        vmovupd         %ymm3, (%rdx)       /* y[i..i+3] = ...              */
        addq            $32, %rsi           /* 4 doubles                    */
        addq            $32, %rdx
        subq            $4, %rdi
        cmpq            $4, %rdi
        jae             .Lvloop

        /* ---- Stage B: one 128-bit (2-wide) step, at most once ---- */
.Ltail:
        cmpq            $2, %rdi
        jb              .Lscalar
        vmovupd         (%rsi), %xmm2       /* %xmm2 = x[i..i+1]            */
        vmulpd          %xmm1, %xmm2, %xmm2 /* low lanes of %ymm1 = (a,a)   */
        vaddpd          (%rdx), %xmm2, %xmm3
        vmovupd         %xmm3, (%rdx)
        addq            $16, %rsi
        addq            $16, %rdx
        subq            $2, %rdi

        /* ---- Stage C: scalar tail, at most one element ---- */
.Lscalar:
        testq           %rdi, %rdi
        jz              .Ldone
        vmovsd          (%rsi), %xmm2
        vmulsd          %xmm0, %xmm2, %xmm2 /* a * x[i]                     */
        vaddsd          (%rdx), %xmm2, %xmm3/* a*x[i] + y[i]                */
        vmovsd          %xmm3, (%rdx)

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
