/* lower_bound(n, sorted, q, keys, idx)
   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx   (System V)
   Leaf function: uses only caller-saved registers, no stack, no calls. */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:

        /* ---- setup ---------------------------------------------------- */
        bsrq    %rdi, %r9               /* r9 = floor(log2 n)            */
        incl    %r9d                    /* r9 = T = bitlen(n), 1..64     */

        vmovq   %rdi, %xmm12
        vpbroadcastq %xmm12, %ymm5      /* ymm5 = [n,n,n,n]              */
        movq    $1, %rax
        vmovq   %rax, %xmm12
        vpbroadcastq %xmm12, %ymm13     /* ymm13 = [1,1,1,1]             */

        movq    %rdx, %r10
        shrq    $2, %r10                /* r10 = q>>2 = # of 4-key chunks*/
        andq    $3, %rdx                /* rdx = q&3 = # of tail keys    */

        testq   %r10, %r10
        jz      .Ltail

        /* --- main vector loop: 4 queries per chunk ---------------------- */
        .p2align 4
.Lvec:
        vmovdqu (%rcx), %ymm2           /* ymm2 = 4 query keys           */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = lo = 0                 */
        vmovdqa %ymm5, %ymm1            /* ymm1 = hi = n                 */
        movl    %r9d, %r11d             /* r11 = T                       */

        .p2align 4
.Linner:
        vpsubq  %ymm0, %ymm1, %ymm3     /* m = hi - lo                   */
        vpsrlq  $1, %ymm3, %ymm3        /* half = m >> 1                 */
        vpaddq  %ymm3, %ymm0, %ymm3     /* mid = lo + half               */
        vpcmpgtq %ymm0, %ymm1, %ymm9    /* active = (hi > lo)            */
        vpand   %ymm9, %ymm3, %ymm3     /* index 0 for converged lanes   */

        /* load sorted[mid] for the 4 lanes (4 scalar 64-bit loads packed) */
        vextracti128 $1, %ymm3, %xmm7
        vpextrq $0, %xmm7, %rax
        vmovq   (%rsi,%rax,8), %xmm8
        vpextrq $1, %xmm7, %rax
        vpinsrq $1, (%rsi,%rax,8), %xmm8, %xmm8
        vpextrq $0, %xmm3, %rax
        vmovq   (%rsi,%rax,8), %xmm4
        vpextrq $1, %xmm3, %rax
        vpinsrq $1, (%rsi,%rax,8), %xmm4, %xmm4
        vinserti128 $1, %xmm8, %ymm4, %ymm4 /* ymm4 = 4 sorted[mid]      */

        vpcmpgtq %ymm4, %ymm2, %ymm8    /* tag = (key > value)           */
        vpand   %ymm8, %ymm9, %ymm6     /* do_lo = active & tag          */
        vpandn  %ymm8, %ymm9, %ymm10    /* do_hi = active & ~tag         */

        vpsubq  %ymm0, %ymm3, %ymm11    /* mid - lo                      */
        vpaddq  %ymm13, %ymm11, %ymm11  /* d1 = (mid+1) - lo             */
        vpsubq  %ymm3, %ymm1, %ymm7     /* d2 = hi - mid                 */
        vpand   %ymm11, %ymm6, %ymm12
        vpaddq  %ymm12, %ymm0, %ymm0    /* lo = lo + (do_lo ? d1 : 0)    */
        vpand   %ymm7, %ymm10, %ymm12
        vpsubq  %ymm12, %ymm1, %ymm1    /* hi = hi - (do_hi ? d2 : 0)    */

        decl    %r11d
        jnz     .Linner

        vmovdqu %ymm0, (%r8)            /* idx[t..t+3] = lo              */
        addq    $32, %rcx
        addq    $32, %r8
        decq    %r10
        jnz     .Lvec

        /* --- scalar tail: the remaining q%3..q%4 requests --------------- */
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rcx), %r10            /* r10 = key                     */
        addq    $8, %rcx
        xorq    %rax, %rax              /* lo = 0                        */
        movq    %rdi, %r9               /* hi = n                        */

.Ltail_search:
        cmpq    %r9, %rax               /* lo < hi ?                     */
        jge     .Ltail_store
        movq    %r9, %r11
        subq    %rax, %r11
        shrq    $1, %r11
        addq    %rax, %r11              /* mid = lo + (hi - lo) / 2      */
        cmpq    %r10, (%rsi,%r11,8)     /* sorted[mid] - key             */
        jl      .Ltail_lo               /* sorted[mid] < key ?           */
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
