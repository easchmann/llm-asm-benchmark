/*  sort8.S
 *
 *  void sort8(long n, long *a);
 *
 *  n is a positive multiple of 8; every group of 8 consecutive elements
 *  of a is sorted in place (ascending, signed 64-bit comparison).
 *
 *  AVX2 only (no AVX-512), no calls, SysV ABI.
 *
 *  Register use (all caller-saved, so no prologue/epilogue beyond vzeroupper):
 *      rsi  a  (unchanged)
 *      rdi  running pointer for the 8-element groups, later tail base
 *      rcx  end of the full-group region
 *      rdx  tail count (n & 7)
 *      ymm0 = a[p..p+3], ymm1 = a[p+4..p+7], ymm2..ymm5 = scratch
 */

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        cmpq    $0, %rdi
        jle     .Lexit

        movq    %rdi, %rdx
        andq    $7, %rdx                /* rdx = t = n & 7 (tail elements)   */
        andq    $-8, %rdi               /* number of elements in full groups */
        leaq    (%rsi,%rdi,8), %rcx     /* rcx = end of last full group      */
        movq    %rsi, %rdi              /* rdi = p (running pointer)         */

        cmpq    %rcx, %rdi
        jae     .Ltail                  /* no complete group (n < 8)         */

        .p2align 4
.Lloop:
        vmovdqu (%rdi), %ymm0           /* e0 e1 e2 e3  (lanes 0..3)         */
        vmovdqu 32(%rdi), %ymm1         /* e4 e5 e6 e7  (lanes 0..3)         */

        /*
         * Sorting network in registers.
         *
         * A comparator between lanes i<j of one register is implemented by
         *   vpermq    : s_l = x_partner(l)
         *   vpcmpgtq  : m   = (x > s)  (all-ones / zeros per qword)
         *   vpblendvb : M   = min(x,s),  X = max(x,s)
         *   vpblendd  : place M at the lower lane, X at the higher lane
         *
         * Two disjoint comparators share one permute and one compare.
         * vpermq immediates give the source index of every lane:
         *   0xB1 : 0<->1, 2<->3
         *   0x4E : 0<->2, 1<->3
         *   0xD8 : 1<->2
         *   0x1B : full lane reversal
         */

        /* ---------- sort ymm0 : (0,1)(2,3) then (0,2)(1,3) then (1,2) ------ */
        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4        /* min */
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5        /* max */
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm0        /* min @0,2  max @1,3 */

        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm0        /* min @0,1  max @2,3 */

        vpermq    $0xD8, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0x30, %ymm5, %ymm4, %ymm0        /* min @1     max @2   */

        /* ---------- sort ymm1 : same network ---------------------------- */
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm1

        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm1

        vpermq    $0xD8, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0x30, %ymm5, %ymm4, %ymm1

        /* ---------- bitonic merge of the two sorted halves -------------- */
        /* ymm0 (asc) followed by the reverse of ymm1 (now desc) is bitonic */
        vpermq    $0x1B, %ymm1, %ymm2

        /* half cleaner: compare the two registers lane-wise,
           lower lanes keep the minima, upper lanes the maxima            */
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4        /* minima */
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5        /* maxima */
        vmovdqa   %ymm4, %ymm0
        vmovdqa   %ymm5, %ymm2

        /* back to memory order for the second half                        */
        vpermq    $0x1B, %ymm2, %ymm1

        /* ---------- flatten ymm0: (0,2)(1,3) then (0,1)(2,3) ------------ */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm0        /* min @0,1  max @2,3 */

        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm0        /* min @0,2  max @1,3 */

        /* ---------- flatten ymm1: (0,2)(1,3) then (0,1)(2,3) ------------ */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xF0, %ymm5, %ymm4, %ymm1

        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd  $0xCC, %ymm5, %ymm4, %ymm1

        /* ---------- store the sorted group ------------------------------ */
        vmovdqu   %ymm0, (%rdi)
        vmovdqu   %ymm1, 32(%rdi)

        addq      $64, %rdi           /* next group of 8 elements         */
        cmpq      %rcx, %rdi
        jb        .Lloop

        /*
         * Tail: rdx elements at rdi (= a + 8*(n - rdx)), sorted with a small
         * in-register insertion sort (scalar, no vector traffic).
         */
.Ltail:
        testq     %rdx, %rdx
        jz        .Lexit

        leaq      (%rdi,%rdx,8), %r10 /* one past the tail                */
        leaq      8(%rdi), %r8        /* p = &tail[1]                     */

.Lins_outer:
        cmpq      %r10, %r8
        jae       .Lexit
        movq      (%r8), %rax         /* key = *p                         */
        movq      %r8, %r9            /* q  = p                           */

.Lins_inner:
        cmpq      %rdi, %r9           /* reached the front of the tail?   */
        je        .Lins_store
        movq      -8(%r9), %rcx       /* prev = *(q-1)                    */
        cmpq      %rax, %rcx
        jle       .Lins_store
        movq      %rcx, (%r9)         /* shift right                      */
        subq      $8, %r9
        jmp       .Lins_inner

.Lins_store:
        movq      %rax, (%r9)         /* place the key                    */
        addq      $8, %r8
        jmp       .Lins_outer

.Lexit:
        vzeroupper
        ret

        .size   sort8, .-sort8
