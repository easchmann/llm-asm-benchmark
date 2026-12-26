    .text
    .globl  lower_bound
    .type   lower_bound, @function

/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   rdi = n       number of elements in sorted (>= 1)
 *   rsi = sorted  non-decreasing array of long
 *   rdx = q       number of queries (>= 1)
 *   rcx = keys    query keys
 *   r8  = idx     output
 *
 * idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 *
 * Per query we run a fully branchless binary search on the "base/len"
 * form, which needs no division and keeps len >= 1 throughout:
 *
 *   base = sorted; len = n;
 *   while (len > 1) {
 *       half = len >> 1;                 // 1 <= half < len
 *       if (base[half-1] < key) base += half;   // via cmov
 *       len -= half;                     // len >= 1
 *   }
 *   idx = (base - sorted) + (*base < key);
 *
 * Correctness sketch: the invariant is
 *   all j < (base-sorted)            : sorted[j] <  key
 *   answer in [base-sorted, base-sorted+len]
 * Initially base-sorted = 0, len = n, which satisfies it.
 * With half in [1, len-1]: if base[half-1] < key then sorted[j] < key for
 * all j < (base-sorted)+half, so we may move base forward by half and the
 * answer lies in [base'-sorted, base'-sorted + (len-half)].  Otherwise
 * base[half-1] >= key, so the answer is <= (base-sorted)+(half-1) <
 * (base-sorted)+(len-half)+1, i.e. still within [base-sorted, base-sorted
 * +(len-half)] (since len-half >= half >= 1 implies half-1 <= len-half).
 * At exit len == 1, so the answer is base-sorted or base-sorted+1, decided
 * by comparing *base with key.  When base-sorted == n-1 and *base < key the
 * result is n, which is the required clamp.
 *
 * Registers: rax=base, r11=len, r10=key, rbx=half, rbp=scratch, r9=t.
 * Only SSE2/AVX-legal integer instructions are used; no calls.
 */

lower_bound:
    pushq   %rbx
    pushq   %rbp

    testq   %rdx, %rdx
    jle     .Lreturn                /* q <= 0: nothing to do */
    testq   %rdi, %rdi
    jg      .Lsetup

/* ---- Degenerate n <= 0: every answer is 0 (defensive; spec says n >= 1) */
    xorl    %r9d, %r9d
.Lzero_loop:
    movq    $0, (%r8,%r9,8)
    addq    $1, %r9
    cmpq    %rdx, %r9
    jl      .Lzero_loop
    jmp     .Lreturn

.Lsetup:
    xorl    %r9d, %r9d              /* t = 0 */

    .p2align 4
.Lquery_loop:
    movq    (%rcx,%r9,8), %r10      /* r10 = key */
    movq    %rsi, %rax              /* rax = base = sorted */
    movq    %rdi, %r11              /* r11 = len  = n */

    cmpq    $1, %r11
    jle     .Ltail                  /* n == 1 -> only the tail step */

    .p2align 4
.Lbsearch:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* half = len >> 1, 1 <= half < len */
    subq    %rbx, %r11              /* len -= half, len >= 1 */

    leaq    (%rax,%rbx,8), %rbp     /* rbp = base + half */
    cmpq    %r10, -8(%rbp)          /* compare base[half-1] with key */
    cmovl   %rbp, %rax              /* if base[half-1] < key: base += half */

    cmpq    $1, %r11
    jg      .Lbsearch

.Ltail:
    /* len == 1: answer is (base-sorted) + (*base < key ? 1 : 0) */
    movq    %rax, %rbp
    subq    %rsi, %rbp
    sarq    $3, %rbp                /* rbp = base - sorted (element index) */
    xorl    %ebx, %ebx
    cmpq    %r10, (%rax)            /* *base < key ? */
    setl    %bl
    addq    %rbx, %rbp

    movq    %rbp, (%r8,%r9,8)       /* idx[t] = result */

    addq    $1, %r9
    cmpq    %rdx, %r9
    jl      .Lquery_loop

.Lreturn:
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
