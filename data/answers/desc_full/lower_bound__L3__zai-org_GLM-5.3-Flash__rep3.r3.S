/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * System V AMD64 args: n = %rdi, sorted = %rsi, q = %rdx,
 *                      keys = %rcx, idx = %r8
 *
 * For every key, stores the index of the first element of sorted[]
 * that is >= key (or n if none) into the matching slot of idx[].
 *
 * Implementation: purely integer, branchless (cmov-based) binary
 * search using the lo/hi formulation:
 *
 *     lo = 0; hi = n;
 *     repeat bsr(n)+1 times:          (== ceil(log2(n+1)))
 *         mid = (lo + hi) >> 1;
 *         if (sorted[mid] < key) lo = mid + 1; else hi = mid;
 *     idx = lo;
 *
 * The two outcomes use OPPOSITE conditions: lo is updated with cmovl
 * (sorted[mid] < key) and hi with cmovge (sorted[mid] >= key), so that
 * exactly one of the two narrowings happens per level.  (Using the
 * same predicate for both cmovs would be wrong: on < both would fire,
 * on >= neither.)
 *
 * Under the invariant "every element before lo is < key and every
 * element from hi on is >= key", each level maps the span s = hi-lo
 * to at most floor(s/2), so bsr(n)+1 levels converge exactly and no
 * extra (harmful, since lo==hi cannot be re-narrowed) iteration is
 * ever executed.  The signed comparison is exact for all 64-bit
 * values (SF != OF is a correct total order even across wraparound).
 *
 * For instruction-level parallelism, the main loop handles TWO keys
 * per iteration; the searches are independent, so their loads overlap
 * dynamically, and the left-over q % 2 keys go through a single-key
 * loop.  No SIMD instructions are used at all, so this is safe on any
 * x86-64 machine.
 *
 * Clobbered: rax, rdx, rdi, r9, r10, r11, rcx (arg regs/scratch).
 * Callee-saved rbx, rbp, r12-r15 are preserved.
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

    mov     %rdi, %r15              /* r15 = n */
    mov     %rdx, %r14              /* r14 = keys left to process */

    /* ---------------- two keys per outer iteration ---------------- */
.Lpair:
    cmp     $2, %r14
    jb      .Lsingle

    mov     (%rcx), %r12            /* key A */
    mov   8(%rcx), %r13            /* key B */
    xor     %eax, %eax              /* loA = 0 */
    xor     %edx, %edx              /* loB = 0 */
    mov     %r15, %rbx              /* hiA = n */
    mov     %r15, %rbp              /* hiB = n */

    bsr     %r15, %rdi              /* rdi = level count = bsr(n)+1 */
    inc     %rdi

    .p2align 4
.Llevels2:
    /* --- search A --- */
    mov     %rax, %r9               /* r9 = loA + hiA (lea/add avoid flags)   */
    add     %rbx, %r9
    shr     $1, %r9                 /* r9 = midA                              */
    lea   1(%r9), %r10             /* r10 = midA + 1 (lea keeps flags intact) */
    cmp     %r12, (%rsi,%r9,8)      /* flags: sorted[midA] - keyA              */
    cmovl   %r10, %rax              /* sorted[midA] <  keyA ? loA = midA+1     */
    cmovge  %r9,  %rbx              /* sorted[midA] >= keyA ? hiA = midA       */

    /* --- search B --- */
    mov     %rdx, %r9
    add     %rbp, %r9
    shr     $1, %r9
    lea   1(%r9), %r10
    cmp     %r13, (%rsi,%r9,8)
    cmovl   %r10, %rdx
    cmovge  %r9,  %rbp

    dec     %rdi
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

    mov     (%rcx), %r12            /* key */
    xor     %eax, %eax              /* lo = 0 */
    mov     %r15, %rbx              /* hi = n */

    bsr     %r15, %rdi
    inc     %rdi

    .p2align 4
.Llevels1:
    mov     %rax, %r9
    add     %rbx, %r9
    shr     $1, %r9
    lea   1(%r9), %r10
    cmp     %r12, (%rsi,%r9,8)
    cmovl   %r10, %rax
    cmovge  %r9,  %rbx
    dec     %rdi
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
