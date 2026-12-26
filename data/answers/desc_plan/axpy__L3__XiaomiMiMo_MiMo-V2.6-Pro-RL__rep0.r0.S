        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* SysV AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y.
           Per plan: vector loop over n & ~3 elements (32 bytes/iter),
           scalar tail over n & 3 elements (8 bytes/iter).
           No callee-saved registers used, no stack frame. */

        /* ymm0 = [a, a, a, a]; lane 0 (xmm0) stays = a for the tail */
        vbroadcastsd    %xmm0, %ymm0

        /* rcx = n & ~3  (vector-region element count) */
        movq            %rdi, %rcx
        andq            $-4, %rcx

        /* r8 = y + 8*(n & ~3)  (exclusive end of vector region) */
        leaq            (%rdx,%rcx,8), %r8
        /* r9 = y + 8*n          (exclusive end of the whole array) */
        leaq            (%rdx,%rdi,8), %r9

        /* pre-test: skip vector loop if n & ~3 == 0 */
        cmpq            %r8, %rdx
        jae             .Ltail

.Lvec:
        vmovupd         (%rsi), %ymm1          /* load 4 x-elements   */
        vmulpd          %ymm0, %ymm1, %ymm1    /* a*x[i..i+3]         */
        vaddpd          (%rdx), %ymm1, %ymm1   /* + y[i..i+3]         */
        vmovupd         %ymm1, (%rdx)          /* store back to y     */
        addq            $32, %rsi
        addq            $32, %rdx
        cmpq            %r8, %rdx
        jb              .Lvec

.Ltail:
        /* pre-test: skip tail loop if n & 3 == 0 */
        cmpq            %r9, %rdx
        jae             .Ldone

.Lscalar:
        vmovsd          (%rsi), %xmm1          /* load x[i]           */
        vmulsd          %xmm0, %xmm1, %xmm1    /* a*x[i]              */
        vaddsd          (%rdx), %xmm1, %xmm1   /* + y[i]              */
        vmovsd          %xmm1, (%rdx)          /* store back to y     */
        addq            $8, %rsi
        addq            $8, %rdx
        cmpq            %r9, %rdx
        jb              .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
