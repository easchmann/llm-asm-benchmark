/* prefix_sum: out[i] = sum of a[0..i]  (AVX2, AT&T syntax)
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Main loop handles 8 elements (two ymm vectors) per iteration using the
 * classic log-step in-register scan:
 *     x += x shifted left by 1 element (zero filled)
 *     x += x shifted left by 2 elements (zero filled)
 * then the running total (broadcast in ymm2) is added, and the new running
 * total is taken from the top lane.  A scalar loop finishes the <8 remainder.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        vpxor           %xmm3, %xmm3, %xmm3     /* ymm3 = 0 (blend source)      */
        vpxor           %xmm2, %xmm2, %xmm2     /* ymm2 = running sum broadcast */
        xor             %eax, %eax              /* i = 0                        */
        lea             -8(%rdi), %r8           /* limit = n - 8                */
        cmp             %r8, %rax
        jg              .Ltail                  /* n < 8 -> scalar only         */

        .p2align 4
.Lloop8:
        vmovdqu         (%rsi,%rax,8), %ymm0    /* a[i   .. i+3]                */
        vmovdqu         32(%rsi,%rax,8), %ymm1  /* a[i+4 .. i+7]                */

        /* ---- in-vector scan of ymm0 ---- */
        vpermq          $0x90, %ymm0, %ymm4     /* [x0,x0,x1,x2]                */
        vpblendd        $0x03, %ymm3, %ymm4, %ymm4  /* [ 0,x0,x1,x2]            */
        vpaddq          %ymm4, %ymm0, %ymm0
        vpermq          $0x40, %ymm0, %ymm4     /* [y0,y0,y0,y1]                */
        vpblendd        $0x0F, %ymm3, %ymm4, %ymm4  /* [ 0, 0,y0,y1]            */
        vpaddq          %ymm4, %ymm0, %ymm0     /* full 4-element prefix        */

        /* ---- in-vector scan of ymm1 ---- */
        vpermq          $0x90, %ymm1, %ymm5
        vpblendd        $0x03, %ymm3, %ymm5, %ymm5
        vpaddq          %ymm5, %ymm1, %ymm1
        vpermq          $0x40, %ymm1, %ymm5
        vpblendd        $0x0F, %ymm3, %ymm5, %ymm5
        vpaddq          %ymm5, %ymm1, %ymm1

        /* ---- carry in the running total, store, carry out ---- */
        vpaddq          %ymm2, %ymm0, %ymm0
        vmovdqu         %ymm0, (%rdx,%rax,8)
        vpermq          $0xFF, %ymm0, %ymm2     /* broadcast last sum           */
        vpaddq          %ymm2, %ymm1, %ymm1
        vmovdqu         %ymm1, 32(%rdx,%rax,8)
        vpermq          $0xFF, %ymm1, %ymm2     /* broadcast last sum           */

        add             $8, %rax
        cmp             %r8, %rax
        jle             .Lloop8

.Ltail:
        vmovq           %xmm2, %rcx             /* s = running sum              */
        cmp             %rdi, %rax
        jge             .Ldone

        .p2align 4
.Ltailloop:
        add             (%rsi,%rax,8), %rcx
        mov             %rcx, (%rdx,%rax,8)
        inc             %rax
        cmp             %rdi, %rax
        jl              .Ltailloop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum
        .section        .note.GNU-stack,"",@progbits
