/*
 * lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * For one key K the answer equals #{ i in [0,n) : sorted[i] < K }, which is
 * found with a binary search (lo/hi invariant; range is [lo,hi); result = lo).
 *
 * Vectorization: 4 keys at a time are binary searched in lock step (AVX2,
 * 4 x 64-bit lanes).  The remaining (q & 3) keys use the same binary search in
 * scalar code.  sorted is only ever touched at sorted[m] with 0 <= m < n, so
 * no alignment or "multiple of 4" assumptions exist anywhere.
 *
 * Order of arguments (System V, x86-64):
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %rbx              /* rbx = n (constant for the whole call) */
        movq    %rsi, %r12              /* r12 = sorted                          */
        movq    %rdx, %r13              /* r13 = q                               */
        andq    $3, %r13                /* r13 = q & 3  (scalar tail count)      */
        movq    %rdx, %r11
        shrq    $2, %r11                /* r11 = q >> 2 (vector group count)     */
        /* rcx = keys pointer (advances), r8 = idx pointer (advances) */

        /* ------- constants ------- */
        vmovq           %rbx, %xmm9
        vpbroadcastq    %xmm9, %ymm9            /* ymm9  = [ n n n n ] */
        vpxor           %ymm10, %ymm10, %ymm10
        vpcmpeqd        %ymm10, %ymm10, %ymm10  /* all ones            */
        vpsrlq          $63, %ymm10, %ymm10     /* ymm10 = [ 1 1 1 1 ] */

        testq   %r11, %r11
        je      .Lscalar_prep

        /************** vector part: groups of 4 keys **************/
        .p2align 4
.Lvec_group:
        vmovdqu (%rcx), %ymm2                   /* ymm2 = 4 keys       */
        vpxor   %ymm0, %ymm0, %ymm0             /* lo = 0              */
        vmovdqa %ymm9, %ymm1                    /* hi = n              */

        .p2align 4
.Lvec_iter:
        /* active = (hi > lo) per lane (all ones / all zeros) */
        vpcmpgtq   %ymm0, %ymm1, %ymm3
        vptest     %ymm3, %ymm3
        je         .Lvec_store

        /* mid = lo + ((hi - lo) >> 1)   (no overflow: 0 <= mid < hi) */
        vpsubq     %ymm0, %ymm1, %ymm6
        vpsrlq     $1, %ymm6, %ymm6
        vpaddq     %ymm0, %ymm6, %ymm4

        /* probe index = mid AND active  (0 for finished lanes),
           gather mask = active, so signed-out lanes are never read */
        vpand      %ymm3, %ymm4, %ymm7
        vmovdqa    %ymm3, %ymm8
        vpgatherqq %ymm8, (%r12, %ymm7, 8), %ymm5

        /* cmp = (probe < key)  =  (key > probe), restricted to active */
        vpcmpgtq   %ymm5, %ymm2, %ymm6
        vpand      %ymm3, %ymm6, %ymm6

        /* lo = cmp ? mid + 1 : lo */
        vpaddq     %ymm10, %ymm4, %ymm8
        vpblendvb  %ymm6, %ymm8, %ymm0, %ymm0

        /* hi = (~cmp & active) ? mid : hi */
        vpandn     %ymm3, %ymm6, %ymm6
        vpblendvb  %ymm6, %ymm4, %ymm1, %ymm1

        jmp        .Lvec_iter

.Lvec_store:
        vmovdqu %ymm0, (%r8)                    /* 4 finished lower bounds */
        addq    $32, %rcx
        addq    $32, %r8
        decq    %r11
        jnz     .Lvec_group

        /************** scalar tail: 0..3 keys **************/
.Lscalar_prep:
        testq   %r13, %r13
        je      .Ldone

        .p2align 4
.Lscalar_key:
        movq    (%rcx), %rdx                    /* rdx = key */
        xorl    %eax, %eax                      /* lo = 0    */
        movq    %rbx, %r9                       /* hi = n    */

        .p2align 4
.Lscalar_iter:
        cmpq    %rax, %r9
        jbe     .Lscalar_store                  /* range empty => lo == result */
        movq    %r9, %r10
        subq    %rax, %r10
        shrq    $1, %r10
        addq    %rax, %r10                      /* mid = lo + ((hi - lo) >> 1) */
        movq    (%r12, %r10, 8), %rdi           /* probe = sorted[mid]         */
        leaq    1(%r10), %rsi                   /* mid + 1                     */
        cmpq    %rdx, %rdi                      /* probe vs key (signed)       */
        cmovl   %rsi, %rax                      /* probe <  key -> lo = mid+1  */
        cmovge  %r10, %r9                       /* probe >= key -> hi = mid    */
        jmp     .Lscalar_iter

.Lscalar_store:
        movq    %rax, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %r13
        jnz     .Lscalar_key

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section        .note.GNU-stack,"",@progbits
