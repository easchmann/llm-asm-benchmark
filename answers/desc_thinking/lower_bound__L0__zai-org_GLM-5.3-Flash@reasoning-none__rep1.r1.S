/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in [0, q):
 *   lo = 0, hi = n
 *   while (lo < hi) { mid = lo + (hi - lo) / 2;
 *                     if (sorted[mid] < keys[t]) lo = mid + 1; else hi = mid; }
 *   idx[t] = lo;
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Callee-saved registers used: rbx, r12 (saved and restored).
 * Clobbers: rax, rdx, r9, r10, r11 and the flags register.
 *
 * Note: comments use C comment syntax only, since the .S file is run
 * through the C preprocessor, where lines starting with the comment
 * character would be misparsed as directives.
 */

    .text
    .p2align 4
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push %rbx
    push %r12

    mov  %rdx, %rbx                  /* rbx = q (number of queries) */
    xor  %r9d, %r9d                  /* r9  = t = 0 */
    test %rbx, %rbx
    je   .Ldone                      /* q == 0: nothing to do (defensive) */

.Louter:                              /* ---- per-query loop ---- */
    mov  (%rcx,%r9,8), %r10           /* r10 = key = keys[t] */
    xor  %eax, %eax                   /* rax = lo = 0 */
    mov  %rdi, %r11                   /* r11 = hi = n */
    .p2align 4
.Linner:                              /* ---- binary search, branchless body ---- */
    cmp  %r11, %rax                   /* lo vs hi */
    jge  .Lstore                      /* keep looping while lo < hi */
    mov  %r11, %rdx
    sub  %rax, %rdx                   /* rdx = hi - lo */
    shr  $1, %rdx                     /* rdx = (hi - lo) / 2 */
    add  %rax, %rdx                   /* rdx = mid = lo + (hi - lo) / 2 */
    lea  1(%rdx), %r12                /* r12 = mid + 1 */
    cmp  %r10, (%rsi,%rdx,8)          /* flags = sorted[mid] - key */
    cmovl %r12, %rax                  /* sorted[mid] <  key : lo = mid + 1 */
    cmovge %rdx, %r11                 /* sorted[mid] >= key : hi = mid */
    jmp  .Linner

    .p2align 4
.Lstore:
    mov  %rax, (%r8,%r9,8)            /* idx[t] = lo */
    inc  %r9                          /* t++ */
    cmp  %rbx, %r9
    jb   .Louter                      /* t < q ? */

.Ldone:
    pop  %r12
    pop  %rbx
    ret

    .size lower_bound, .-lower_bound
