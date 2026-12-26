/* histogram(long n, const long *data, long nbins, long *hist) */
/* System V x86-64: rdi=n, rsi=data, rdx=nbins, rcx=hist */

    .globl histogram
    .type histogram, @function

histogram:
    /* Clear hist: hist[0..nbins-1] = 0 */
    movq    $0, %rax            /* loop index b */
    cmpq    $0, %rdx
    jle     .Ldone_clear

.Lclear_loop:
    movq    $0, (%rcx,%rax,8)   /* hist[b] = 0 */
    incq    %rax
    cmpq    %rdx, %rax
    jl      .Lclear_loop

.Ldone_clear:
    /* Count: for i in 0..n-1: hist[data[i]]++ */
    movq    $0, %rax            /* loop index i */
    cmpq    $0, %rdi
    jle     .Lret

.Lcount_loop:
    movq    (%rsi,%rax,8), %r8  /* r8 = data[i] */
    incq    (%rcx,%r8,8)        /* hist[data[i]]++ */
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lcount_loop

.Lret:
    ret

    .size histogram, .-histogram
