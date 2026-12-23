/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * SysV args: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 *
 * Algorithm: binary-lifting lower bound.
 *
 *   F(p) = (p == 0) || (sorted[p-1] < key)   is TRUE for p <= ans, FALSE otherwise,
 *   so ans = max { p in [0,n] : F(p) }.  Starting from p = 0 we walk the bits of ans:
 *
 *       cand = p + k        (k = 2^floor(log2 n) ... 1)
 *       cand = min(cand, n) (keeps the read sorted[cand-1] in bounds)
 *       if (sorted[cand-1] < key) p = cand
 *
 * The clamp can never disturb the greedy walk: whenever cand <= ans <= n no
 * clamping happens, and if cand > n the step is only accepted when sorted[n-1] < key,
 * i.e. when the true answer really is n.
 *
 * Four searches are interleaved to keep 4 independent dependency chains in flight.
 */
    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                 /* alignment + slot holding the constant k */

    movq    %rdx, %r9                /* r9 = q                       */
    movq    %r8,  %rdx               /* rdx = idx                    */

    /* k = 2^floor(log2(n)), obtained with BSR (n >= 1) */
    movq    %rcx, %rbx               /* park the keys pointer        */
    bsrq    %rdi, %rax               /* rax = index of MSB of n      */
    movq    $1, %r8
    movq    %rax, %rcx               /* %cl = shift count            */
    shlq    %cl, %r8                 /* r8 = k                       */
    movq    %rbx, %rcx               /* rcx = keys                   */
    movq    %r8, (%rsp)              /* keep k for the next block    */

/* ---- main loop: 4 keys per block ------------------------------------ */
.Lmain:
    cmpq    $4, %r9
    jb      .Ltail

    movq    (%rcx), %r14             /* key1 */
    movq    8(%rcx), %r15            /* key2 */
    movq    16(%rcx), %rbx           /* key3 */
    movq    24(%rcx), %rbp           /* key4 */

    xorl    %r10d, %r10d             /* p1 = 0 */
    xorl    %r11d, %r11d             /* p2 = 0 */
    xorl    %r12d, %r12d             /* p3 = 0 */
    xorl    %r13d, %r13d             /* p4 = 0 */

    movq    (%rsp), %r8              /* k */

.Lbits4:
    /* search 1 */
    movq    %r10, %rax
    addq    %r8, %rax
    cmpq    %rdi, %rax               /* cand ? n                     */
    cmovg   %rdi, %rax               /* cand = min(cand, n)          */
    cmpq    -8(%rsi,%rax,8), %r14    /* key1 ? sorted[cand-1]        */
    cmovg   %rax, %r10               /* sorted[cand-1] < key1 -> p1  */

    /* search 2 */
    movq    %r11, %rax
    addq    %r8, %rax
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax
    cmpq    -8(%rsi,%rax,8), %r15
    cmovg   %rax, %r11

    /* search 3 */
    movq    %r12, %rax
    addq    %r8, %rax
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax
    cmpq    -8(%rsi,%rax,8), %rbx
    cmovg   %rax, %r12

    /* search 4 */
    movq    %r13, %rax
    addq    %r8, %rax
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax
    cmpq    -8(%rsi,%rax,8), %rbp
    cmovg   %rax, %r13

    shrq    %r8                      /* k >>= 1                      */
    jnz     .Lbits4

    movq    %r10, (%rdx)
    movq    %r11, 8(%rdx)
    movq    %r12, 16(%rdx)
    movq    %r13, 24(%rdx)

    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %r9
    jmp     .Lmain

/* ---- tail: 1..3 remaining keys ------------------------------------- */
.Ltail:
    testq   %r9, %r9
    jz      .Ldone

.Lone:
    movq    (%rcx), %r14             /* key                           */
    xorl    %r10d, %r10d             /* p = 0                         */
    movq    (%rsp), %r8              /* k                             */

.Lbits1:
    movq    %r10, %rax
    addq    %r8, %rax
    cmpq    %rdi, %rax
    cmovg   %rdi, %rax
    cmpq    -8(%rsi,%rax,8), %r14
    cmovg   %rax, %r10
    shrq    %r8
    jnz     .Lbits1

    movq    %r10, (%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r9
    jnz     .Lone

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
