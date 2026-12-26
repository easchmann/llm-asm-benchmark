/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every key t the result is the smallest index lo in [0, n] with
 * sorted[lo] >= keys[t] (or n if there is no such index).  The reference
 * loop is executed as a binary search with a compile time constant number
 * of steps:  the interval [lo, hi) halves every step, therefore after
 * K = bsr(n) + 1 steps hi == lo == answer always holds and the loop may be
 * fully unrolled / kept branch free.
 *
 * Queries are processed four at a time; the four searches are interleaved so
 * that the four chains of dependent loads overlap.  Before the steps are run
 * the two constant results are handled:
 *
 *      key <= sorted[0]      ->  answer = 0
 *      key >  sorted[n-1]    ->  answer = n
 *
 * In the remaining case the answer is inside [1, n-1], so the probe index
 * mid = (lo+hi)/2 is always inside [0, n-1] - even after convergence.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    /* stack: [rsp] = n, [rsp+8] = K, [rsp+16] = &sorted[0], [rsp+24] = &sorted[n-1] */
    mov    %rdi, (%rsp)
    mov    %rsi, %r15
    mov    %rsi, 16(%rsp)
    mov    %rcx, %r12
    mov    %r8,  %r13
    mov    %rdx, %rbp

    bsr    %rdi, %rax
    inc    %rax
    mov    %rax, 8(%rsp)

    lea    -1(%r15,%rdi,8), %rax
    mov    %rax, 24(%rsp)

    cmp    $4, %rbp
    jb     .Ltail

    /* ---------------- 4 queries at a time ---------------- */
    .p2align 4
.Lgroup:
    mov    8(%rsp), %r14              /* step counter = K */

    mov    16(%rsp), %rsi             /* lo0 = 0                    */
    xor    %edi, %edi                 /* lo1 = 0                    */
    xor    %r8d, %r8d                 /* lo2 = 0                    */
    xor    %r9d, %r9d                 /* lo3 = 0                    */
    mov    (%rsp), %rax               /* hi0 = n                    */
    mov    %rax, %r10                 /* hi1 = n                    */
    mov    %rax, %r11                 /* hi2 = n                    */
    mov    %rax, %rcx                 /* hi3 = n                    */

    /* key0: 0 or n ? */
    mov    (%r12), %rbx
    cmp    %rbx, (%r15)               /* sorted[0] - key */
    jg     .Lg0a                      /* sorted[0] > key  -> lo0 = 0 */
    cmp    %rbx, 24(%rsp)             /* key - sorted[n-1] */
    jg     .Lg0b                      /* key > sorted[n-1] -> lo0 = n */
    mov    (%r15,%rax,8), %rdx        /* v = sorted[mid], hi0 == n  */
    add    %rdx, %rdx                 /* 2*v, clears CF             */
    sbb    %rbx, %rbx                 /* v >= key ? 0 : -1          */
    lea    1(%rax), %rdx              /* n + 1                      */
    and    %rbx, %rdx                 /* (v >= key) ? 0 : (n+1)&-1  */
    lea    -1(%rdx,%rax), %rsi        /* lo0 = ((v >= key) ? n : (n+1)&-1) - 1 */
    jmp    .Lg0z
.Lg0a:
    xor    %eax, %eax                 /* hi0 = 0 */
    jmp    .Lg0z
.Lg0b:
    mov    %rax, %rsi                 /* lo0 = n (keep hi0 = n) */
.Lg0z:

    /* key1 */
    mov    8(%r12), %rbx
    cmp    %rbx, (%r15)
    jg     .Lg1a
    cmp    %rbx, 24(%rsp)
    jg     .Lg1b
    mov    (%r15,%r10,8), %rdx
    add    %rdx, %rdx
    sbb    %rbx, %rbx
    lea    1(%r10), %rdx
    and    %rbx, %rdx
    lea    -1(%rdx,%r10), %rdi
    jmp    .Lg1z
.Lg1a:
    xor    %r10d, %r10d
    jmp    .Lg1z
.Lg1b:
    mov    %r10, %rdi
.Lg1z:

    /* key2 */
    mov    16(%r12), %rbx
    cmp    %rbx, (%r15)
    jg     .Lg2a
    cmp    %rbx, 24(%rsp)
    jg     .Lg2b
    mov    (%r15,%r11,8), %rdx
    add    %rdx, %rdx
    sbb    %rbx, %rbx
    lea    1(%r11), %rdx
    and    %rbx, %rdx
    lea    -1(%rdx,%r11), %r8
    jmp    .Lg2z
.Lg2a:
    xor    %r11d, %r11d
    jmp    .Lg2z
.Lg2b:
    mov    %r11, %r8
.Lg2z:

    /* key3 */
    mov    24(%r12), %rbx
    cmp    %rbx, (%r15)
    jg     .Lg3a
    cmp    %rbx, 24(%rsp)
    jg     .Lg3b
    mov    (%r15,%rcx,8), %rdx
    add    %rdx, %rdx
    sbb    %rbx, %rbx
    lea    1(%rcx), %rdx
    and    %rbx, %rdx
    lea    -1(%rdx,%rcx), %r9
    jmp    .Lg3z
.Lg3a:
    xor    %ecx, %ecx
    jmp    .Lg3z
.Lg3b:
    mov    %rcx, %r9
.Lg3z:

    /* interleaved branch free binary search for the four keys */
    .p2align 4
.Lstep:
    /* key 0 ------------------------------------------------ */
    lea    (%rsi,%rax), %rdx
    shr    $1, %rdx                    /* mid0 */
    mov    (%r15,%rdx,8), %rbx         /* v0 */
    cmp    (%r12), %rbx                /* v0 - key0 */
    lea    1(%rdx), %rbx
    cmovl  %rbx, %rsi                  /* lo0 = mid0+1 */
    cmovge %rdx, %rax                  /* hi0 = mid0   */

    /* key 1 ------------------------------------------------ */
    lea    (%rdi,%r10), %rdx
    shr    $1, %rdx
    mov    (%r15,%rdx,8), %rbx
    cmp    8(%r12), %rbx
    lea    1(%rdx), %rbx
    cmovl  %rbx, %rdi
    cmovge %rdx, %r10

    /* key 2 ------------------------------------------------ */
    lea    (%r8,%r11), %rdx
    shr    $1, %rdx
    mov    (%r15,%rdx,8), %rbx
    cmp    16(%r12), %rbx
    lea    1(%rdx), %rbx
    cmovl  %rbx, %r8
    cmovge %rdx, %r11

    /* key 3 ------------------------------------------------ */
    lea    (%r9,%rcx), %rdx
    shr    $1, %rdx
    mov    (%r15,%rdx,8), %rbx
    cmp    24(%r12), %rbx
    lea    1(%rdx), %rbx
    cmovl  %rbx, %r9
    cmovge %rdx, %rcx

    dec    %r14
    jnz    .Lstep

    mov    %rsi, (%r13)
    mov    %rdi, 8(%r13)
    mov    %r8, 16(%r13)
    mov    %r9, 24(%r13)
    add    $32, %r12
    add    $32, %r13
    sub    $4, %rbp
    cmp    $4, %rbp
    jae    .Lgroup

    /* ---------------- one query at a time ---------------- */
    .p2align 4
.Ltail:
    test   %rbp, %rbp
    jz     .Ldone

    mov    16(%rsp), %rsi             /* lo = 0  (also base from stack) */
    mov    (%rsp), %rax               /* hi = n */
    mov    8(%rsp), %r10              /* steps = K */

    mov    (%r12), %rbx
    cmp    %rbx, (%r15)
    jg     .Lt0a                       /* sorted[0] > key -> answer 0 */
    cmp    %rbx, 24(%rsp)
    jg     .Lt0b                       /* key > sorted[n-1] -> answer n */
    mov    (%r15,%rax,8), %rdx
    add    %rdx, %rdx
    sbb    %rbx, %rbx
    lea    1(%rax), %rdx
    and    %rbx, %rdx
    lea    -1(%rdx,%rax), %rsi
    jmp    .Ltstep
.Lt0a:
    xor    %eax, %eax
    jmp    .Ltstep
.Lt0b:
    mov    %rax, %rsi

    .p2align 4
.Ltstep:
    lea    (%rsi,%rax), %rdx
    shr    $1, %rdx
    mov    (%r15,%rdx,8), %rbx
    cmp    (%r12), %rbx
    lea    1(%rdx), %rbx
    cmovl  %rbx, %rsi
    cmovge %rdx, %rax
    dec    %r10
    jnz    .Ltstep

    mov    %rsi, (%r13)
    add    $8, %r12
    add    $8, %r13
    dec    %rbp
    jnz    .Ltail

.Ldone:
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size  lower_bound, .-lower_bound

    .section .note.GNU-stack, "", @progbits
