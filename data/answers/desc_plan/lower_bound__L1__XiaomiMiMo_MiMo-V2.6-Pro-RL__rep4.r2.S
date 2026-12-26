        /* ---------------------------------------------------------------- */
        /* void lower_bound(long n, const long *sorted, long q,              */
        /*                  const long *keys, long *idx);                    */
        /*                                                                 */
        /* System V AMD64 arguments:                                        */
        /*     rdi = n           rsi = sorted     rdx = q                   */
        /*     rcx = keys        r8  = idx                                  */
        /*                                                                 */
        /* For every key k:                                                 */
        /*     idx[t] = smallest i in 0..n with i == n or sorted[i] >= k.   */
        /*                                                                 */
        /* Algorithm: branchless binary search on the length,               */
        /*     lo = 0, len = n                                              */
        /*     while (len > 0) {                                            */
        /*         half = len >> 1;   mid = lo + half;                      */
        /*         if (sorted[mid] < k) { lo = mid + 1; len -= half + 1; }  */
        /*         else               { len = half; }                      */
        /*     }                                                            */
        /*     answer = lo                                                  */
        /* Strength reductions used:                                        */
        /*     cond ? (len - half - 1) : half  ==  (len - (cond & 1)) >> 1  */
        /*     cond ? (mid + 1)       : lo     ==  lo + (cond & (half + 1)) */
        /*                                                                 */
        /* Four searches run concurrently in one ymm register set, groups   */
        /* of 4 query keys at a time; every remainder is handled with lane   */
        /* masks (masked key load / masked idx store, gather mask).          */
        /* ---------------------------------------------------------------- */

        .text
        .p2align 4

        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:

        /* ------------------- callee-saved registers ------------------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ------------------- move arguments into place ---------------- */
        movq    %rdi, %r12              /* r12 = n  (constant)          */
        movq    %rsi, %r13              /* r13 = sorted (constant)      */
        movq    %rcx, %r14              /* r14 = keys (walked by +32)   */
        movq    %r8,  %r15              /* r15 = idx (walked by +32)    */
        movq    %rdx, %rbx              /* rbx = remaining query count  */

        /* ------------------- vector constants ------------------------ */
        vpxor    %ymm8, %ymm8, %ymm8           /* ymm8  = 0  (all lanes) */
        vpcmpeqq %ymm8, %ymm8, %ymm9           /* ymm9  = -1 (all lanes) */
        vpsrlq   $63, %ymm9, %ymm12            /* ymm12 = 1  (all lanes) */
        movq     %r12, %xmm15
        vpbroadcastq %xmm15, %ymm10            /* ymm10 = n  (all lanes) */

        /* =================== group loop (4 keys) ===================== */
.Lgroup:
        movl    $4, %edx
        movq    %rbx, %rax
        cmpq    %rdx, %rax              /* flags: rax ? 4               */
        cmova   %rdx, %rax              /* rax = min(4, remaining keys) */

        /* tail lane mask for this group (1..4 valid lanes)             */
        /* byte offset inside the table is 32 * (valid-1); a SIB scale  */
        /* of 32 is not encodable, so the scaling is done separately.   */
        leaq    .Lmasks(%rip), %rdx
        movq    %rax, %rsi
        shlq    $5, %rsi                /* rsi = 32 * valid_lanes       */
        vmovdqu -32(%rdx,%rsi), %ymm11  /* ytail, lanes 0..valid-1      */

        vpmaskmovq (%r14), %ymm11, %ymm0  /* ymm0 = 4 keys, masked      */

        vpxor    %ymm1, %ymm1, %ymm1      /* ymm1 = lo = 0              */
        vpand    %ymm11, %ymm10, %ymm2    /* ymm2 = len = n on live lanes */

        vpcmpeqq %ymm8, %ymm2, %ymm13     /* lanes with len == 0        */
        vpxor    %ymm13, %ymm9, %ymm6     /* ymm6 = active lanes        */

        /* =================== inner search loop ======================= */
.Lsearch:
        vptest   %ymm6, %ymm6
        jz       .Lsearch_done             /* all lanes converged        */

        vpsrlq   $1, %ymm2, %ymm14         /* half = len >> 1            */
        vpaddq   %ymm14, %ymm1, %ymm3      /* mid  = lo + half           */

        vmovdqa  %ymm6, %ymm7              /* gather mask (is clobbered) */
        vpgatherqq %ymm7, (%r13,%ymm3,8), %ymm4  /* ymm4 = sorted[mid]  */

        vpcmpgtq %ymm4, %ymm0, %ymm5       /* cond = key > sorted[mid]   */
        vpand    %ymm6, %ymm5, %ymm5       /* freeze converged lanes     */

        vpaddq   %ymm12, %ymm14, %ymm13    /* half + 1                   */
        vpand    %ymm5, %ymm13, %ymm13
        vpaddq   %ymm13, %ymm1, %ymm1      /* lo += cond & (half+1)      */

        vpand    %ymm5, %ymm12, %ymm15     /* cond ? 1 : 0               */
        vpsubq   %ymm15, %ymm2, %ymm2      /* len - (cond & 1)           */
        vpsrlq   $1, %ymm2, %ymm2          /* >> 1  == new length        */

        vpcmpeqq %ymm8, %ymm2, %ymm13
        vpxor    %ymm13, %ymm9, %ymm6      /* active = (len != 0)        */
        jmp      .Lsearch

        /* =================== group epilogue ========================== */
.Lsearch_done:
        vpmaskmovq %ymm1, %ymm11, (%r15)    /* idx[t] = lo, masked        */

        addq     $32, %r14
        addq     $32, %r15
        subq     $4, %rbx
        jg       .Lgroup

        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbx
        ret
        .size   lower_bound, .-lower_bound

        /* Lane masks, 32 bytes each, for 1, 2, 3 and 4 active lanes.    */
        /* lane 0 occupies the lowest 8 bytes.                           */
        .section .rodata
        .p2align 5
.Lmasks:
        .quad   -1,  0,  0,  0
        .quad   -1, -1,  0,  0
        .quad   -1, -1, -1,  0
        .quad   -1, -1, -1, -1

        .section .note.GNU-stack,"",@progbits
