/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI, GNU assembler (AT&T syntax).
 * For each of the q keys, binary search for the index of the first
 * element of sorted[] that is >= key; index n if no such element.
 *
 * Register usage:
 *   r10 = sorted (constant), r11 = n (constant), r12 = remaining query count,
 *   rbx = pointer into keys (advances), r8 = pointer into idx (advances),
 *   per key: r9 = key, rdi = base, rdx = len, rax/rcx = temporaries.
 * Only callee-saved registers touched are rbx and r12 (saved/restored).
 */
    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    push %rbx
    push %r12
    mov  %rdi, %r11          /* r11 = n */
    mov  %rsi, %r10          /* r10 = sorted */
    mov  %rdx, %r12          /* r12 = q (queries remaining) */
    mov  %rcx, %rbx          /* rbx = keys pointer */

.Lqloop:
    test %r12, %r12
    jz   .Ldone
    mov  (%rbx), %r9         /* r9 = key */
    add  $8, %rbx
    xor  %edi, %edi          /* base = 0 */
    mov  %r11, %rdx          /* len = n */
    /* invariant: 0 <= base, base + len <= n, answer in [base, base+len] */

.Lbs:
    test %rdx, %rdx
    jz   .Lstore             /* len == 0  =>  answer = base */
    mov  %rdx, %rax
    shr  $1, %rax            /* rax = half = len / 2 */
    lea  (%rdi,%rax), %rcx   /* rcx = mid = base + half */
    cmpq (%r10,%rcx,8), %r9  /* compare sorted[mid] with key */
    jge  .Lge                /* sorted[mid] >= key -> answer in [base, mid] */

    /* sorted[mid] < key: base = mid + 1, len = len - half - 1 */
    lea  1(%rcx), %rdi
    sub  %rax, %rdx
    dec  %rdx
    jmp  .Lbs

.Lge:
    /* sorted[mid] >= key: len = half */
    mov  %rax, %rdx
    jmp  .Lbs

.Lstore:
    mov  %rdi, (%r8)         /* idx[i] = base */
    add  $8, %r8
    dec  %r12
    jmp  .Lqloop

.Ldone:
    pop  %r12
    pop  %rbx
    ret
    .size lower_bound, .-lower_bound
