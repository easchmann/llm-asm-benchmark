/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64 args:  n = %rdi, sorted = %rsi, q = %rdx,
 *                       keys = %rcx, idx = %r8
 *
 * For every key, stores the index of the first element of sorted[]
 * that is >= key (or n if none) into the matching slot of idx[].
 *
 * Algorithm: branchless (cmov) binary search in the "lo / remaining
 * length" formulation, which is safe with respect to out-of-bounds
 * accesses and can never overshoot:
 *
 *     lo = 0; len = n;
 *     while (len > 0) {
 *         half = len >> 1;
 *         if (sorted[lo + half] < key)
 *             lo += half + 1, len -= half + 1;   // answer is above mid
 *         else
 *             len = half;                        // answer is mid or below
 *     }
 *     idx = lo;
 *
 * Invariant: every element before lo is < key and the answer lies in
 * [lo, lo+len].  Therefore lo + len <= n always holds, so the accessed
 * index lo + half <= lo + len - 1 <= n - 1 is ALWAYS in bounds - even
 * when the key is greater than every element (the previous cmov-based
 * lo/hi version could probe sorted[n] on its final iteration and
 * overwrite the correct result n with garbage).  Both branches shrink
 * len strictly (len' <= ceil(len/2)-1 or len/2 <= len-1 for len >= 1),
 * so the loop terminates and converges exactly; when len hits 0 the
 * loop exits and lo is the answer.  The signed comparison is exact
 * for all 64-bit values (SF != OF is a correct total order).
 *
 * For instruction-level parallelism the main loop handles TWO keys
 * per iteration; the searches are independent, so their loads and
 * comparisons overlap dynamically.  Each search keeps its own lo /
 * len / key registers and shares four scratch registers, which are
 * consumed before the next search's cmp sets the flags.  Left-over
 * q % 2 keys go through a single-key loop with the same body.
 *
 * Clobbered: rax, rdx, rdi, rcx, rsi, r8-r11 (args/scratch),
 *            plus callee-saved rbx, rbp, r12-r15 (pushed/popped).
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15              /* r15 = n (needed for every search) */
    mov     %rdx, %r14              /* r14 = keys left to process        */

    /* ---------------- two keys per outer iteration ---------------- */
.Lpair:
    cmp     $2, %r14
    jb      .Lsingle

    mov     (%rcx), %r12            /* r12 = key A */
    mov   8(%rcx), %r13            /* r13 = key B */
    xor     %eax, %eax              /* rax = loA = 0 */
    xor     %edx, %edx              /* rdx = loB = 0 */
    mov     %r15, %rbx              /* rbx = lenA = n */
    mov     %r15, %rbp              /* rbp = lenB = n */

    .p2align 4
.Llevels2:
    /* --- search A (only while lenA > 0) --- */
    test    %rbx, %rbx
    jz      .LdoB
    mov     %rbx, %r9               /* r9  = lenA                 */
    shr     $1, %r9                 /* r9  = half                 */
    lea   (%r9,%rax), %r10          /* r10 = mid  = loA + half    */
    mov     %rbx, %rdi
    sub     %r9,  %rdi              /* rdi  = lenA - half         */
    dec     %rdi                    /* rdi  = lenA - half - 1     */
    lea   1(%r10), %r11             /* r11 = loA + half + 1       */
    cmp     %r12, (%rsi,%r10,8)     /* flags: sorted[mid] - keyA  */
    mov     %r9,  %rbx              /* lenA = half         (>=)   */
    cmovl   %rdi, %rbx              /* lenA = lenA-half-1  (<)    */
    cmovl   %r11, %rax              /* loA  = loA+half+1   (<)    */

.LdoB:
    /* --- search B (only while lenB > 0) --- */
    test    %rbp, %rbp
    jz      .Lchk2
    mov     %rbp, %r9
    shr     $1, %r9
    lea   (%r9,%rdx), %r10
    mov     %rbp, %rdi
    sub     %r9,  %rdi
    dec     %rdi
    lea   1(%r10), %r11
    cmp     %r13, (%rsi,%r10,8)
    mov     %r9,  %rbp
    cmovl   %rdi, %rbp
    cmovl   %r11, %rdx

.Lchk2:
    mov     %rbp, %r9
    or      %rbx, %r9               /* both lens zero?            */
    jnz     .Llevels2

    mov     %rax, (%r8)             /* result A */
    mov     %rdx, 8(%r8)            /* result B */
    add     $16, %rcx
    add     $16, %r8
    sub     $2, %r14
    jmp     .Lpair

    /* ---------------- left-over single keys ---------------- */
.Lsingle:
    test    %r14, %r14
    jz      .Ldone

    mov     (%rcx), %r12            /* r12 = key    */
    xor     %eax, %eax              /* rax = lo = 0 */
    mov     %r15, %rbx              /* rbx = len = n */

    .p2align 4
.Llevels1:
    mov     %rbx, %r9               /* r9  = len                 */
    shr     $1, %r9                 /* r9  = half                */
    lea   (%r9,%rax), %r10          /* r10 = mid  = lo + half    */
    mov     %rbx, %rdi
    sub     %r9,  %rdi
    dec     %rdi                    /* rdi  = len - half - 1     */
    lea   1(%r10), %r11             /* r11 = lo + half + 1       */
    cmp     %r12, (%rsi,%r10,8)     /* flags: sorted[mid] - key  */
    mov     %r9,  %rbx              /* len = half         (>=)   */
    cmovl   %rdi, %rbx              /* len = len-half-1   (<)    */
    cmovl   %r11, %rax              /* lo  = lo+half+1    (<)    */
    test    %rbx, %rbx
    jnz     .Llevels1

    mov     %rax, (%r8)
    add     $8, %rcx
    add     $8, %r8
    dec     %r14
    jmp     .Lsingle

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
