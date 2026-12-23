/* x86-64 assembly implementation of scal(long n, double a, double *x)
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi.
 * Vectorized with AVX2 (256-bit) loops, scalar tail handled at the end. */

        .text
        .globl  scal
        .type   scal, @function
scal:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx            /* callee-saved, used for pointer */
        /* align stack to 16 bytes: push rbp + push rbx = 16 bytes entry */

        movq    %rdi, %r8       /* n */
        movq    %rsi, %rbx      /* x pointer (callee-saved) */

        /* Build a vector of a's: vbcbroadcast a into ymm0 */
        vbroadcastsd %xmm0, %ymm1

        cmpq    $4, %r8
        jl      .Lscalar

        /* Adjust n for vector loop granularity */
        movq    %r8, %rcx
        andq    $-4, %rcx       /* multiple of 4 */

.Lvec_loop:
        vmovupd (%rbx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)
        addq    $32, %rbx
        subq    $4, %rcx
        jnz     .Lvec_loop

        /* Handle tail: total n - (n & -4) elements, but we tracked rcx=0.
           Recompute remaining count. */
        movq    %r8, %rcx
        andq    $3, %rcx        /* remainder 0..3 */
        testq   %rcx, %rcx
        jz      .Ldone
        jmp     .Lscalar_tail

.Lscalar:
        /* n < 4: use scalar loop for all n elements */
        movq    %rbx, %rdx
        movq    %r8, %rcx
.Lscalar_loop:
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lscalar_loop
        jmp     .Ldone

.Lscalar_tail:
        /* Add tail loop for underscore overwritten above; correct by reading from displaced pointer.
         * After Lvec_loop, %rbx points to tail region. These remain count = rcx.
         */
.Ltail_loop:
        vmovsd  (%rbx), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx)
        addq    $8, %rbx
        decq    %rcx
        jnz     .Ltail_loop

.Ldone:
        popq    %rbx
        popq    %rbp
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
