/* lower_bound for sorted long array, x86-64 System V, AT&T syntax */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) */
/*   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx                            */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    /* n >= 1 and q >= 1 are guaranteed, but stay safe anyway. */
    testq   %rdx, %rdx
    jle     .Ldone
    testq   %rdi, %rdi
    jle     .Lall_zero

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * Branchless binary search, "step" / power-of-two decomposition.
     *
     * Let base = 0, len = n.  Repeatedly:
     *     half = len >> 1
     *     base += (sorted[base + half] < key) ? (len - half) : 0
     *     len   = half
     * until len == 0.  Result is base.
     *
     * This computes exactly the same value as the reference lo/hi loop:
     * in the reference loop, with lo=base, hi=base+len, mid = base + half,
     * either lo becomes mid+1 = base+half+1 (new len = len-half-1) or
     * hi becomes mid (new len = half).  Using (len-half) instead of
     * (len-half-1)... would differ, so we instead keep the exact form:
     *
     *     half = len >> 1                      ( = (hi-lo)/2 )
     *     if (sorted[base+half] < key) { base = base+half+1; len = len-half-1; }
     *     else                         {                     len = half;      }
     *
     * Both updates are selected with CMOVcc, so no data-dependent branches.
     */

    movq    %rdi, %r9           /* r9 = n (initial len)                 */
    xorl    %r10d, %r10d        /* loop counter t = 0                   */

.Lquery:
    movq    (%rcx,%r10,8), %r11 /* r11 = keys[t]                        */
    xorl    %ebx, %ebx          /* base = 0                             */
    movq    %r9,  %rbp          /* len  = n                             */

    testq   %rbp, %rbp
    jz      .Lstore

.Lstep:
    movq    %rbp, %r12
    shrq    $1, %r12            /* half = len >> 1 (len >= 1, so fine)  */

    leaq    (%rbx,%r12), %r13   /* mid = base + half                    */
    movq    (%rsi,%r13,8), %r14 /* sorted[mid]                          */

    leaq    1(%r13), %r15       /* base_if_lt = mid + 1                 */
    movq    %rbp, %rax
    subq    %r12, %rax
    decq    %rax                /* len_if_lt = len - half - 1           */

    cmpq    %r11, %r14          /* sorted[mid] < key ?                  */
    cmovlq  %r15, %rbx          /* base = mid + 1                       */
    cmovlq  %rax, %r12          /* len  = len - half - 1  (else half)   */
    movq    %r12, %rbp

    testq   %rbp, %rbp
    jg      .Lstep

.Lstore:
    movq    %rbx, (%r8,%r10,8)  /* idx[t] = base                        */
    incq    %r10
    cmpq    %rdx, %r10
    jl      .Lquery

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

.Lall_zero:
    /* n <= 0: every answer is 0 (defensive; spec says n >= 1). */
    xorl    %eax, %eax
    xorl    %r9d, %r9d
.Lzloop:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lzloop
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
