/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * GNU as, AT&T syntax, System V AMD64:
 *      %rdi = n     %rsi = sorted     %rdx = q     %rcx = keys     %r8 = idx
 *
 * For every key k:  idx = min{ j : sorted[j] >= k }, or n if there is none.
 *
 * Keys are consumed 8 at a time: all 8 lanes run a branchless binary
 * search in lockstep.  sorted[mid] for the 8 different mids is fetched
 * with vpgatherqq; lanes whose search already finished have their gather
 * masked off, so no out-of-bounds access can occur (a finished lane may
 * hold lo == n).  The remaining q % 8 keys use a scalar binary search.
 *
 * NOTE: an AVX2 gather instruction CLEARS the mask bits of the elements
 * it loaded, i.e. it destroys its mask register.  The live mask is
 * therefore copied to a spare register (ymm13) BEFORE the gather, and
 * the copy -- not the consumed register -- masks the comparison.  (The
 * previous version ANDed 'p' with the post-gather mask register, which
 * is always zero, so no vector lane ever advanced.)
 *
 * Per-lane invariant:  sorted[0..lo-1] < key <= sorted[lo+len..n-1]
 * (out-of-range sides vacuous);  the answer is lo once len reaches 0.
 */
        .text
        .p2align 4
        .globl lower_bound
        .type  lower_bound, @function
lower_bound:
        push    %rbx

        /* r9  = q & 7   -> keys done one by one at the end
         * r10 = q >> 3  -> number of full 8-key blocks            */
        mov     %rdx, %r9
        and     $7, %r9
        mov     %rdx, %r10
        shr     $3, %r10

        /* vector constants */
        vpxor          %ymm10, %ymm10, %ymm10   /* ymm10 = 0               */
        mov            $1, %eax
        vmovq          %rax, %xmm11
        vpbroadcastq   %xmm11, %ymm11           /* ymm11 = {1,1,1,1}       */
        vmovq          %rdi, %xmm12
        vpbroadcastq   %xmm12, %ymm12           /* ymm12 = {n,n,n,n}       */

        test    %r10, %r10
        je      .Ltail

/* ---------------- 8 keys binary-searched in parallel -------------------- */
.Lblock:
        vmovups        (%rcx), %ymm0            /* ymm0 = keys[0..7]       */
        vmovaps        %ymm12, %ymm1            /* ymm1 = len[] = n        */
        vpxor          %ymm2, %ymm2, %ymm2      /* ymm2 = lo[]  = 0        */
.Lvec:
        vpcmpgtq       %ymm10, %ymm1, %ymm7     /* live = (len > 0)        */
        vmovdqa        %ymm7, %ymm13            /* save live: gather eats  */
        vpsrlq         $1, %ymm1, %ymm3         /* half = len >> 1         */
        vpaddq         %ymm11, %ymm3, %ymm4     /* half1 = half + 1        */
        vpaddq         %ymm2, %ymm3, %ymm5      /* mid = lo + half         */

        vpgatherqq     %ymm7, (%rsi,%ymm5,8), %ymm8 /* val = sorted[mid]   */
        vpcmpgtq       %ymm8, %ymm0, %ymm6      /* p = key > val           */
        vpand          %ymm13, %ymm6, %ymm6     /* p &= live (saved copy!) */

        /* len' = half + (p ? len - 2*half - 1 : 0)
                       = p ? len - (half+1) : half                       */
        vpsubq         %ymm4, %ymm1, %ymm8      /* len - (half + 1)        */
        vpsubq         %ymm3, %ymm8, %ymm8      /* minus half (= delta)    */
        vpand          %ymm6, %ymm8, %ymm8      /* delta & p               */
        vpaddq         %ymm3, %ymm8, %ymm1      /* len = half + that       */

        /* lo' = lo + (p ? half + 1 : 0)                          */
        vpand          %ymm6, %ymm4, %ymm9      /* step = (half+1) & p     */
        vpaddq         %ymm2, %ymm9, %ymm2      /* lo += step              */

        vptest         %ymm1, %ymm1
        jnz            .Lvec

        vmovups        %ymm2, (%r8)             /* store the 8 results     */
        add            $64, %rcx
        add            $64, %r8
        dec            %r10
        jnz            .Lblock

/* ---------------- scalar tail (q % 8 keys) ------------------------------ */
.Ltail:
        test    %r9, %r9
        je      .Ldone
.Lskey:
        mov     (%rcx), %rax                    /* key                     */
        xor     %ebx, %ebx                      /* lo = 0                  */
        mov     %rdi, %rdx                      /* len = n                 */
.Lssearch:
        test    %rdx, %rdx
        je      .Lsstore
        mov     %rdx, %r11
        shr     $1, %r11                        /* half = len >> 1         */
        lea     (%rbx,%r11), %r10               /* mid = lo + half         */
        cmp     %rax, (%rsi,%r10,8)             /* sorted[mid] vs key      */
        jge     .Lsup                           /* sorted[mid] >= key      */
        lea     1(%r10), %rbx                   /* lo = mid + 1            */
        lea     -1(%rdx), %rdx
        sub     %r11, %rdx                      /* len = len - half - 1    */
        jmp     .Lssearch
.Lsup:
        mov     %r11, %rdx                      /* len = half              */
        jmp     .Lssearch
.Lsstore:
        mov     %rbx, (%r8)                     /* *idx = lo               */
        add     $8, %r8
        add     $8, %rcx
        dec     %r9
        jnz     .Lskey
.Ldone:
        pop     %rbx
        ret

        .size lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
