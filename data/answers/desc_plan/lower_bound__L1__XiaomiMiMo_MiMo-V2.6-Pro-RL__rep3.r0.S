/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 *
 *   idx[t] = smallest i in [0,n] with i==n or sorted[i] >= keys[t]
 *
 * AVX2: 4 queries per 256-bit group (4 x 64-bit long).  Every group runs a
 * lane-parallel binary search (lo=0, hi=n, mid=lo+((hi-lo)>>1), reads
 * sorted[mid] through vpgatherqq, compares with vpcmpgtq, merges with
 * vpblendvb).  A final masked group (q & 3 keys) reuses exactly the same
 * search code; masked loads/stores (vpmaskmovq) guarantee that nothing is
 * read or written outside keys[0..q-1] and idx[0..q-1].
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rcx, %r12              /* r12 = keys cursor              */
        movq    %r8,  %r13              /* r13 = idx  cursor              */
        movq    %rdx, %rax
        andq    $-4, %rax               /* 4*floor(q/4)                   */
        leaq    (%rcx,%rax,8), %r14     /* end of the 4-wide groups       */
        movq    %rdx, %rbx
        andq    $3, %rbx                /* 0..3 remaining queries         */

        vpcmpeqd %ymm9, %ymm9, %ymm9    /* full-group mask = all ones     */

        cmpq    %r14, %r12
        jae     .Ltail                  /* q < 4: only the masked group   */

        .p2align 4
.Lgroup:
        vmovdqu  (%r12), %ymm0          /* 4 keys                         */
        vpxor    %ymm1, %ymm1, %ymm1    /* lo = 0                         */
        vpbroadcastq %rdi, %ymm2        /* hi = n                         */

.Lenter:                                /* in: ymm0 = keys, ymm9 = mask   */
        .p2align 4
.Lkloop:
        vpcmpgtq %ymm1, %ymm2, %ymm5    /* act = (hi > lo)                */
        vptest   %ymm5, %ymm5           /* all lanes done?                */
        jz       .Lkend

        vpsubq   %ymm1, %ymm2, %ymm8    /* diff = hi - lo                 */
        vpsrlq   $1, %ymm8, %ymm8       /* diff/2                         */
        vpaddq   %ymm8, %ymm1, %ymm3    /* mid = lo + ((hi-lo)>>1)        */

        vpand    %ymm5, %ymm3, %ymm11   /* gather index; inactive -> 0    */
        vpxor    %ymm4, %ymm4, %ymm4    /* clear value destination        */
        vmovdqa  %ymm5, %ymm10          /* gather clobbers the mask       */
        vpgatherqq %ymm10, (%rsi,%ymm11,8), %ymm4   /* sorted[mid]        */

        vpcmpgtq %ymm4, %ymm0, %ymm6    /* lt = (key > value)             */

        vpcmpeqd %ymm8, %ymm8, %ymm8
        vpsrlq   $63, %ymm8, %ymm8      /* {1,1,1,1}                      */
        vpaddq   %ymm8, %ymm3, %ymm8    /* mid + 1                        */

        vpand    %ymm5, %ymm6, %ymm7    /* m1 = act & lt                  */
        vpxor    %ymm7, %ymm5, %ymm10   /* m2 = act & ~lt                 */
        vpblendvb %ymm7, %ymm8, %ymm1, %ymm1   /* lo = m1 ? mid+1 : lo    */
        vpblendvb %ymm10, %ymm3, %ymm2, %ymm2  /* hi = m2 ? mid  : hi    */
        jmp      .Lkloop

.Lkend:
        vpmaskmovq %ymm1, %ymm9, (%r13) /* idx[t..t+3] = answers          */
        addq     $32, %r12
        addq     $32, %r13
        cmpq     %r14, %r12
        jb       .Lgroup

.Ltail:
        testq    %rbx, %rbx
        jz       .Ldone
        vpbroadcastq %rbx, %ymm10
        vmovdqu  .Lcidx(%rip), %ymm11   /* {0,1,2,3}                      */
        vpcmpgtq %ymm11, %ymm10, %ymm9  /* lanes i < r enabled            */
        xorq     %rbx, %rbx             /* exactly one tail group         */
        vpxor    %ymm0, %ymm0, %ymm0
        vpmaskmovq (%r12), %ymm9, %ymm0 /* remaining keys (masked load)   */
        vpxor    %ymm1, %ymm1, %ymm1
        vpbroadcastq %rdi, %ymm2
        jmp      .Lenter                /* reuse the same search code     */

.Ldone:
        vzeroupper
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbx
        ret
        .size    lower_bound, .-lower_bound

        .section .rodata
        .balign 32
.Lcidx:
        .quad    0, 1, 2, 3

        .section .note.GNU-stack,"",@progbits
