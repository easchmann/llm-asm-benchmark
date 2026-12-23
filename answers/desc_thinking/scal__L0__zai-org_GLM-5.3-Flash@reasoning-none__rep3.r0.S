/*
 * void scal(long n, double a, double *x)
 *
 * Computes: for (i = 0; i < n; i++) x[i] = a * x[i];
 * x is updated in place, n is a runtime value (n >= 1).
 *
 * System V AMD64 ABI arguments:
 *   %rdi  - n      (long)
 *   %xmm0 - a      (low 64 bits, double)
 *   %rdx  - x      (double *)
 *
 * All registers used (rdi, rax, rdx, xmm0-2, ymm1-2) are caller-saved,
 * so nothing has to be preserved.  No stack is used and no calls are made.
 *
 * Only VEX-encoded (AVX) instructions are used, no AVX-512.  Keeping
 * everything VEX-encoded avoids SSE/AVX transition penalties, and
 * vzeroupper leaves clean XMM state on exit for the caller.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        /* Paranoia: return immediately if n <= 0 (spec says n >= 1). */
        testq   %rdi, %rdi
        jle     .Ldone

        /* Build ymm1 = { a, a, a, a } */
        vmovddup        %xmm0, %xmm1            /* xmm1 = { a, a }           */
        vinsertf128     $1, %xmm1, %ymm1, %ymm1 /* ymm1 = { a, a, a, a }     */

        /*
         * Scalar head loop: process the 0..3 doubles that bring the
         * pointer to a 32 byte boundary (purely for performance; the
         * vector loop uses unaligned load/store and would also be
         * correct on any other alignment).  Never process more than
         * the n elements that are left.
         */
        movq    %rdx, %rax
        negq    %rax
        andl    $31, %eax               /* bytes until 32B alignment ...  */
        shrl    $3, %eax                /* ... counted in doubles: 0..3   */
        cmpq    %rdi, %rax
        cmovae  %rdi, %rax              /* head = min(head, n)            */
        subq    %rax, %rdi              /* remaining element count        */

.Lhead:
        testl   %eax, %eax
        je      .Lmain
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        subl    $1, %eax
        jmp     .Lhead

        /* Main loop: four doubles (one full YMM register) per iteration. */
.Lmain:
        cmpq    $4, %rdi
        jb      .Ltail
        vmovupd (%rdx), %ymm2                   /* unaligned load is allowed  */
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %rdx
        subq    $4, %rdi
        jmp     .Lmain

        /* Scalar tail loop for the final 0..3 elements. */
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack,"",@progbits
