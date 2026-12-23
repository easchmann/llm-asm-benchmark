    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
     rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

   Branchless binary search by descending power-of-two steps.
   For each query the inner loop runs exactly bsr(n)+1 times and
   contains no data-dependent branch, so there is nothing for the
   branch predictor to get wrong.

   Register map in the query loop:
     r9  = n
     rsi = sorted
     rdx = remaining query count
     rdi = keys cursor
     r8  = idx cursor
     r10 = p (largest power of two <= n)
     rax = base
     r11 = step
     rbx = key
     rbp = candidate base+step
     rcx = probe index / scratch
     r12 = loaded value                                           */

lower_bound:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12

    testq   %rdx, %rdx
    jle     .Lret                   /* q <= 0                      */
    testq   %rdi, %rdi
    jle     .Lzero_fill             /* n <= 0 -> every answer is 0 */

    movq    %rdi, %r9               /* r9 = n                      */
    movq    %rcx, %rdi              /* rdi = keys, frees rcx       */

    /* p = 1 << bsr(n)  (largest power of two <= n) */
    bsrq    %r9, %rcx               /* n >= 1, result defined      */
    movl    $1, %r10d
    shlq    %cl, %r10               /* r10 = p                     */

    .p2align 4
.Lquery:
    movq    (%rdi), %rbx            /* key = keys[t]               */
    xorl    %eax, %eax              /* base = 0                    */
    movq    %r10, %r11              /* step = p                    */

    .p2align 4
.Lstep:
    leaq    (%rax,%r11), %rbp       /* cand = base + step          */
    leaq    -1(%rbp), %rcx          /* probe = cand - 1            */

    /* clamp probe into [0, n-1] so the load is always legal */
    leaq    -1(%r9), %r12           /* n - 1                       */
    cmpq    %r12, %rcx
    cmovgq  %r12, %rcx              /* probe = min(probe, n-1)     */

    movq    (%rsi,%rcx,8), %r12     /* v = sorted[probe]           */

    /* if cand > n, neutralise v so the update below declines */
    cmpq    %r9, %rbp
    cmovgq  %rbx, %r12              /* v = key  =>  v < key false  */

    /* base = (v < key) ? cand : base */
    cmpq    %rbx, %r12
    cmovlq  %rbp, %rax

    shrq    $1, %r11                /* step /= 2                   */
    jnz     .Lstep

    movq    %rax, (%r8)             /* idx[t] = base               */
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rdx
    jnz     .Lquery

.Lret:
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* n <= 0: lo = hi = 0 immediately, so write zeros. */
    .p2align 4
.Lzero_fill:
    xorl    %eax, %eax
.Lzf_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lzf_loop
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
