/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y = L x, with L lower-triangular (row-major), only entries j <= i used.
 *
 * System V ABI:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Strategy: for each row i, compute the dot product of the row prefix
 * L[i][0..i] with x[0..i].  The dot product uses two 4-wide AVX
 * accumulators (8 doubles per iteration), a 4-wide epilogue step and a
 * scalar tail, so only elements with j <= i are ever read.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        test    %rdi, %rdi
        jle     .Ldone                  /* nothing to do if n <= 0 */

        xor     %r8d, %r8d              /* r8  = i (row index)            */
        mov     %rsi, %r9               /* r9  = &L[i*n] (current row)    */

.Louter:
        lea     1(%r8), %r11            /* r11 = i + 1 = row length       */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator A                  */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator B                  */
        xor     %r10d, %r10d            /* r10 = j                        */

        mov     %r11, %rax
        and     $-8, %rax               /* rax = length rounded down to 8 */

        /* --- 8 doubles per iteration, two independent accumulators --- */
.Lvec8:
        cmp     %rax, %r10
        jae     .Lvec8_done
        vmovupd (%r9,%r10,8), %ymm1
        vmulpd  (%rdx,%r10,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%r9,%r10,8), %ymm3
        vmulpd  32(%rdx,%r10,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        add     $8, %r10
        jmp     .Lvec8
.Lvec8_done:

        /* --- at most one 4-wide step remains (length mod 8 is 0..7) --- */
        mov     %r11, %rax
        sub     %r10, %rax
        cmp     $4, %rax
        jb      .Ltail_setup
        vmovupd (%r9,%r10,8), %ymm1
        vmulpd  (%rdx,%r10,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r10

.Ltail_setup:
        /* --- horizontal reduction of the two accumulators --- */
        vaddpd  %ymm2, %ymm0, %ymm0     /* merge accumulators             */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0.lo = 4 partial sums -> 2  */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0.lo = total of vector sums */

        /* --- scalar tail: 0..3 remaining elements --- */
.Ltail:
        cmp     %r11, %r10
        jae     .Lstore
        vmovsd  (%r9,%r10,8), %xmm1
        vmulsd  (%rdx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %r10
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = dot product             */
        lea     (%r9,%rdi,8), %r9       /* advance row pointer by n*8     */
        inc     %r8
        cmp     %rdi, %r8
        jne     .Louter

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
