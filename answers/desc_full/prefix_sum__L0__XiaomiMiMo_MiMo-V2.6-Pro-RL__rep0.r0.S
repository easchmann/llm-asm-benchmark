/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = a[0] + a[1] + ... + a[i]    (0 <= i < n)
 *
 * System V AMD64 ABI:  rdi = n,  rsi = &a[0],  rdx = &out[0]
 *
 * The only cross-iteration dependency is the carry between blocks, so the
 * running sum is kept broadcast in a vector register (ymm3 = [s,s,s,s]) and
 * added to every element of a 4-element block.  Inside a block the cumulative
 * sum is built with AVX2 shifts/permutes:
 *
 *     x = [x0, x1, x2, x3]
 *     y = x + (x << 8 bytes, per 128-bit lane) = [x0, x0+x1, x2, x2+x3]
 *     s2 = y[1] = x0+x1                 (vpermq broadcast)
 *     p  = y + [0, 0, s2, s2]           = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *     out|block = p + [s,s,s,s]
 *     s = out|block [3]
 *
 * The n & 3 leading elements are handled by a short scalar loop first, so the
 * remaining n & ~3 elements fall into whole 4-element blocks.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .align  16
prefix_sum:
        /* ---- scalar head: process the first r = n & 3 elements ---- */
        movq    %rdi, %rcx              /* rcx = r = n & 3                */
        andq    $3, %rcx
        xorq    %r8, %r8                /* s = 0                          */
        xorq    %r9, %r9                /* i = 0                          */
.Lhead:
        testq   %rcx, %rcx
        je      .Lhead_done
        movq    (%rsi,%r9,8), %r10
        addq    %r10, %r8               /* s += a[i]                      */
        movq    %r8, (%rdx,%r9,8)       /* out[i] = s                     */
        incq    %r9
        decq    %rcx
        jmp     .Lhead

.Lhead_done:
        leaq    (%rsi,%r9,8), %rsi      /* a   += r                       */
        leaq    (%rdx,%r9,8), %rdx      /* out += r                       */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n/4 blocks               */
        je      .Ldone                  /* n < 4: everything is done      */

        vmovq   %r8, %xmm3
        vpbroadcastq %xmm3, %ymm3       /* ymm3 = [s, s, s, s]            */
        vmovdqu .Lmask(%rip), %ymm4     /* ymm4 = [0, 0, ~0, ~0]          */

        .align  16
.Lloop:
        vmovdqu (%rsi), %ymm0           /* x  = [x0, x1, x2, x3]          */
        vpslldq $8, %ymm0, %ymm1        /*    = [ 0, x0,  0, x2]          */
        vpaddq  %ymm1, %ymm0, %ymm0     /* y  = [x0, x0+x1, x2, x2+x3]    */
        vpermq  $0x55, %ymm0, %ymm2     /* s2 = x0+x1, broadcast          */
        vpand   %ymm4, %ymm2, %ymm2     /*    = [ 0,  0, s2, s2]          */
        vpaddq  %ymm2, %ymm0, %ymm0     /* p  = block prefix sums         */
        vpaddq  %ymm3, %ymm0, %ymm1     /* out = p + running sum          */
        vmovdqu %ymm1, (%rdx)           /* store out[k .. k+3]            */
        vpermq  $0xFF, %ymm1, %ymm3     /* s = out[3], broadcast for next */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .align  32
.Lmask:
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
