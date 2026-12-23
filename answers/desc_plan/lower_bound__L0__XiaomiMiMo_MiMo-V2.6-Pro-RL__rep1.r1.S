/* lower_bound(n, sorted, q, keys, idx)
   System V AMD64 arguments:
        %rdi = n         (long, >= 1)
        %rsi = sorted    (const long *, n elements, non-decreasing)
        %rdx = q         (long, >= 1)
        %rcx = keys      (const long *, q elements)
        %r8  = idx       (long *, q elements, output)

   Leaf function: only caller-saved registers are used, the stack is not
   touched and nothing is called.

   4 independent binary searches run in parallel in one YMM register.
   T = bitlen(n) = floor(log2 n) + 1 iterations always bring every lane
   to lo == hi, which is the C answer.  The remaining q & 3 queries are
   handled by a plain scalar binary search.                              */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:

        /* ---- constants ------------------------------------------------ */
        bsrq    %rdi, %r9               /* r9 = floor(log2 n)            */
        addl    $1, %r9d                /* r9 = T = bitlen(n), >= 1      */

        vmovq   %rdi, %xmm12
        vpbroadcastq %xmm12, %ymm5      /* ymm5 = [n,n,n,n]              */
        movq    $1, %rax
        vmovq   %rax, %xmm12
        vpbroadcastq %xmm12, %ymm13     /* ymm13 = [1,1,1,1]             */

        movq    %rdx, %r10              /* r10 = q >> 2  (4-key chunks)  */
        shrq    $2, %r10
        andq    $3, %rdx                /* rdx = q & 3   (tail queries)  */

        testq   %r10, %r10
        jz      .Ltail

        /* ---- vector loop: 4 queries per chunk -------------------------- */
        .p2align 4
.Lvec:
        vmovdqu (%rcx), %ymm2           /* ymm2 = keys[t..t+3]           */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = lo = 0                 */
        vmovdqa %ymm5, %ymm1            /* ymm1 = hi = n                 */
        movl    %r9d, %r11d             /* r11 = T                       */

        .p2align 4
.Linner:
        vpsubq  %ymm0, %ymm1, %ymm3     /* gap  = hi - lo                */
        vpsrlq  $1, %ymm3, %ymm3        /* half = gap >> 1               */
        vpaddq  %ymm3, %ymm0, %ymm3     /* mid  = lo + half              */
        vpcmpgtq %ymm0, %ymm1, %ymm9    /* ymm9 = active = (lo < hi)     */
        vpand   %ymm9, %ymm3, %ymm3     /* converged lanes: index = 0    */

        /* ymm4 = {sorted[mid0], sorted[mid1], sorted[mid2], sorted[mid3]} */
        vextracti128 $1, %ymm3, %xmm7
        vpextrq $0, %xmm7, %rax
        vmovq   (%rsi,%rax,8), %xmm8
        vpextrq $1, %xmm7, %rax
        vpinsrq $1, (%rsi,%rax,8), %xmm8, %xmm8
        vpextrq $0, %xmm3, %rax
        vmovq   (%rsi,%rax,8), %xmm4
        vpextrq $1, %xmm3, %rax
        vpinsrq $1, (%rsi,%rax,8), %xmm4, %xmm4
        vinserti128 $1, %xmm8, %ymm4, %ymm4

        vpcmpgtq %ymm4, %ymm2, %ymm8    /* ymm8 = tag = (value < key)    */
        vpand   %ymm9, %ymm8, %ymm6     /* do_lo = active & tag          */
        vpxor   %ymm6, %ymm9, %ymm10    /* do_hi = active & ~tag         */

        vpsubq  %ymm0, %ymm3, %ymm11    /* mid - lo                      */
        vpaddq  %ymm13, %ymm11, %ymm11  /* d1 = (mid + 1) - lo           */
        vpsubq  %ymm3, %ymm1, %ymm7     /* d2 = hi - mid                 */
        vpand   %ymm6, %ymm11, %ymm12
        vpaddq  %ymm12, %ymm0, %ymm0    /* lo += (do_lo ? d1 : 0)        */
        vpand   %ymm10, %ymm7, %ymm12
        vpsubq  %ymm12, %ymm1, %ymm1    /* hi -= (do_hi ? d2 : 0)        */

        decl    %r11d
        jnz     .Linner

        vmovdqu %ymm0, (%r8)            /* idx[t..t+3] = lo              */
        addq    $32, %rcx
        addq    $32, %r8
        decq    %r10
        jnz     .Lvec

        /* ---- scalar tail: the remaining q & 3 queries ------------------ */
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rcx), %r10            /* key                           */
        addq    $8, %rcx
        xorq    %rax, %rax              /* lo = 0                        */
        movq    %rdi, %r9               /* hi = n                        */

        .p2align 4
.Ltail_search:
        cmpq    %r9, %rax               /* lo < hi ?                     */
        jge     .Ltail_store
        movq    %r9, %r11
        subq    %rax, %r11
        shrq    $1, %r11
        addq    %rax, %r11              /* mid = lo + (hi - lo) / 2      */
        cmpq    %r10, (%rsi,%r11,8)     /* sorted[mid] ? key             */
        jl      .Ltail_lo               /* sorted[mid] < key             */
        movq    %r11, %r9               /* hi = mid                      */
        jmp     .Ltail_search

.Ltail_lo:
        leaq    1(%r11), %rax           /* lo = mid + 1                  */
        jmp     .Ltail_search

.Ltail_store:
        movq    %rax, (%r8)             /* idx[t] = lo                   */
        addq    $8, %r8
        decq    %rdx
        jnz     .Ltail_loop

.Ldone:
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
