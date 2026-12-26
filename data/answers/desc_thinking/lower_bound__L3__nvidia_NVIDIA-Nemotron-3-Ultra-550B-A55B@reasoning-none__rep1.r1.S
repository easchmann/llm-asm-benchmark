/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every key, find the position of the first element of sorted that is not
 * smaller than the key, or n if there is none, and store it in idx.
 *
 * System V AMD64 ABI:
 *   RDI = n
 *   RSI = sorted
 *   RDX = q
 *   RCX = keys
 *   R8  = idx
 */
.text
.global lower_bound
.type lower_bound, @function
.align 16

lower_bound:
    /* save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r14 = n, r13 = sorted, r12 = q, r15 = keys, rbp = idx */
    movq    %rdi, %r14
    movq    %rsi, %r13
    movq    %rdx, %r12
    movq    %rcx, %r15
    movq    %r8,  %rbp

    /* scalar loop over keys */
    xorq    %rax, %rax        /* i = 0 */
.Lkey_loop:
    cmpq    %r12, %rax
    je      .Ldone

    movq    (%r15,%rax,8), %rdi   /* key */
    /* binary search for key in sorted[0..n) */
    movq    %r14, %r8             /* high = n */
    xorq    %r9, %r9              /* low = 0 */
    jmp     .Lbs_entry
.Lbs_loop:
    movq    %r8, %r10
    subq    %r9, %r10
    shrq    %r10
    leaq    (%r9,%r10), %r11      /* mid = low + (high-low)/2 */
    movq    (%r13,%r11,8), %r10   /* sorted[mid] */
    cmpq    %rdi, %r10
    cmovge  %r11, %r8             /* if sorted[mid] >= key, high = mid */
    cmovl   %r11, %r9             /* else low = mid */
    incq    %r9                   /* low = mid+1 */
.Lbs_entry:
    cmpq    %r9, %r8
    jg      .Lbs_loop
    /* answer in r9 (== r8) */
    movq    %r9, (%rbp,%rax,8)    /* idx[i] = answer */

    incq    %rax
    jmp     .Lkey_loop

.Ldone:
    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
