/*
 * lower_bound(n, sorted, q, keys, idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx   (SysV)
 *
 * For each key k: idx[i] = # of elements of sorted[] that are < k,
 * i.e. the first position p with sorted[p] >= k, or n if there is none.
 *
 * Algorithm: ordinary binary search, but a fixed number of rounds is used
 *     rounds = floor(log2(n)) + 1  ( = bsr(n) + 1 )
 * which is always enough to converge ([lo,hi) shrinks by a factor of at
 * least 2 each round, and one round collapses an interval of size 1).
 * Because the number of rounds is constant, 4 searches are executed in
 * lock step (independent dependency chains -> good ILP / memory-level
 * parallelism); the remaining q & 3 keys are done one at a time.
 *
 * Comparisons are *signed* (long may be negative).
 *
 * The only reason for "clamping" the probe index to n-1 is to avoid ever
 * reading sorted[n]: after a search has converged to n the extra rounds
 * must not touch the array.  Once converged the state stays unchanged.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* stack layout (no calls, just a few counters):
             0(%rsp)  rounds per search
             8(%rsp)  rounds left for the current searches
            16(%rsp)  groups of 4 keys left
            24(%rsp)  tail keys left                                   */
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp

        mov     %rcx, %rbp              /* rbp = keys                    */
        lea     -1(%rdi), %r15          /* r15 = n-1  (clamp bound)      */

        bsr     %rdi, %rax              /* floor(log2 n)                 */
        inc     %rax                    /* rounds                        */
        mov     %rax, (%rsp)

        mov     %rdx, %rax
        shr     $2, %rax                /* groups = q >> 2               */
        mov     %rax, 16(%rsp)
        and     $3, %rdx                /* tail = q & 3                  */
        mov     %rdx, 24(%rsp)

        test    %rax, %rax
        jz      .Ltail

        .p2align 4
.Lgroup:
        mov     (%rsp), %rax
        mov     %rax, 8(%rsp)           /* rounds left                   */

        /* lo_i = 0, hi_i = n   (i = 0..3)                              */
        xor     %rcx, %rcx              /* key 0: lo                     */
        xor     %rdi, %rdi              /* key 1: lo                     */
        xor     %r10, %r10              /* key 2: lo                     */
        xor     %r13, %r13              /* key 3: lo                     */
        lea     1(%r15), %rax           /* n                             */
        mov     %rax, %rdx              /* key 0: hi                     */
        mov     %rax, %r9               /* key 1: hi                     */
        mov     %rax, %r12              /* key 2: hi                     */
        mov     %rax, %r14              /* key 3: hi                     */

        .p2align 4
.Lround:
        /* ---- key 0 : lo=%rcx, hi=%rdx ------------------------------ */
        lea     (%rcx,%rdx), %rax       /* mid = (lo+hi)>>1              */
        shr     $1, %rax
        cmp     %r15, %rax
        cmova   %r15, %rax              /* never read sorted[n]          */
        mov     (%rsi,%rax,8), %r11
        cmp     (%rbp), %r11            /* sorted[mid] - key  (signed)   */
        cmovge  %rax, %rdx              /* >= key : hi = mid             */
        lea     1(%rax), %r11
        cmovl   %r11, %rcx              /* <  key : lo = mid + 1         */

        /* ---- key 1 : lo=%rdi, hi=%r9 ------------------------------- */
        lea     (%rdi,%r9), %rax
        shr     $1, %rax
        cmp     %r15, %rax
        cmova   %r15, %rax
        mov     (%rsi,%rax,8), %r11
        cmp     8(%rbp), %r11
        cmovge  %rax, %r9
        lea     1(%rax), %r11
        cmovl   %r11, %rdi

        /* ---- key 2 : lo=%r10, hi=%r12 ----------------------------- */
        lea     (%r10,%r12), %rax
        shr     $1, %rax
        cmp     %r15, %rax
        cmova   %r15, %rax
        mov     (%rsi,%rax,8), %r11
        cmp     16(%rbp), %r11
        cmovge  %rax, %r12
        lea     1(%rax), %r11
        cmovl   %r11, %r10

        /* ---- key 3 : lo=%r13, hi=%r14 ----------------------------- */
        lea     (%r13,%r14), %rax
        shr     $1, %rax
        cmp     %r15, %rax
        cmova   %r15, %rax
        mov     (%rsi,%rax,8), %r11
        cmp     24(%rbp), %r11
        cmovge  %rax, %r14
        lea     1(%rax), %r11
        cmovl   %r11, %r13

        decq    8(%rsp)
        jnz     .Lround

        /* hi ( == lo ) is the answer for every key                     */
        mov     %rdx,  (%r8)
        mov     %r9,   8(%r8)
        mov     %r12,  16(%r8)
        mov     %r14,  24(%r8)
        add     $32, %r8
        add     $32, %rbp
        decq    16(%rsp)
        jnz     .Lgroup

.Ltail:
        mov     24(%rsp), %rax
        test    %rax, %rax
        jz      .Ldone

        .p2align 4
.Ltail_key:
        xor     %rcx, %rcx              /* lo = 0                        */
        lea     1(%r15), %rdx           /* hi = n                        */
        mov     (%rsp), %rax
        mov     %rax, 8(%rsp)           /* rounds left                   */

.Ltail_round:
        lea     (%rcx,%rdx), %rax
        shr     $1, %rax
        cmp     %r15, %rax
        cmova   %r15, %rax
        mov     (%rsi,%rax,8), %r11
        cmp     (%rbp), %r11
        cmovge  %rax, %rdx
        lea     1(%rax), %r11
        cmovl   %r11, %rcx
        decq    8(%rsp)
        jnz     .Ltail_round

        mov     %rdx, (%r8)             /* hi ( == lo )                  */
        add     $8, %rbp
        add     $8, %r8
        decq    24(%rsp)
        jnz     .Ltail_key

.Ldone:
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
