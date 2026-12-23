/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For every key k:  idx[i] = first index j with sorted[j] >= k, or n if none.
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Register map
 *   rbx : sorted (array base)                 -- saved/restored
 *   r9  : sorted[n-1]      (constant for the whole run)
 *   rsi : n                (constant for the whole run)
 *   rcx : running pointer over 'keys'
 *   r8  : running pointer over 'idx'
 *   rdi : number of keys still to be processed
 *   rax : current key
 *   rdx : l   = lo - 1     (answer is always l + 1)
 *   r10 : hi
 *   r11 : mid (scratch used inside the search)
 *
 * Search invariant:  the result lies in the interval (l, hi], i.e. in [l+1, hi],
 * with hi >= l + 1.  Each step computes mid = (l + hi + 1) / 2 and either sets
 * l = mid (key > sorted[mid]) or hi = mid (key <= sorted[mid]).
 *
 * Termination test: mid == hi  <=>  hi - l == 1  <=>  interval collapsed,
 * because mid = l + ((hi-l+1)/2) equals hi only when hi - l == 1.  The test is
 * performed before the load, so sorted[mid] is never read out of bounds
 * (when the gap is > 1 one has mid <= hi-1 <= n-1).
 *
 * Before the search two cheap special cases are checked:
 *   key <= sorted[0]      -> 0
 *   key >  sorted[n-1]    -> n
 * so the binary search only runs for keys whose answer is in [1, n-1].
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx

        movq    %rsi, %rbx              # rbx = sorted
        movq    %rdi, %rsi              # rsi = n
        movq    %rdx, %rdi              # rdi = q (keys left)

        movq    -8(%rbx,%rsi,8), %r9    # r9 = sorted[n-1]

        testq   %rdi, %rdi              # safety guard (q >= 1 is guaranteed)
        jz      .Lreturn

        .p2align 4
.Lkeys:
        movq    (%rcx), %rax            # rax = key
        addq    $8, %rcx

        cmpq    %rax, (%rbx)            # sorted[0] ? key
        jge     .Lzero                  # sorted[0] >= key   -> 0

        cmpq    %rax, %r9               # sorted[n-1] ? key
        jl      .Lbig                   # sorted[n-1] < key  -> n

        movq    $-1, %rdx               # l  = lo - 1 = -1
        movq    %rsi, %r10              # hi = n

        .p2align 4
.Lbisect:
        leaq    1(%rdx,%r10), %r11      # l + hi + 1
        shrq    %r11                    # mid = (l + hi + 1) >> 1
        cmpq    %r11, %r10              # hi == mid  <=>  gap == 1  <=>  done
        je      .Lstore

        cmpq    %rax, (%rbx,%r11,8)     # sorted[mid] ? key
        cmovl   %r11, %rdx              # sorted[mid] <  key : l  = mid
        cmovge  %r11, %r10              # sorted[mid] >= key : hi = mid
        jmp     .Lbisect

.Lstore:
        leaq    1(%rdx), %rax           # answer = l + 1
        movq    %rax, (%r8)
        jmp     .Lnext

.Lzero:
        movq    $0, (%r8)
        jmp     .Lnext

.Lbig:
        movq    %rsi, (%r8)             # answer = n

.Lnext:
        addq    $8, %r8
        decq    %rdi
        jne     .Lkeys

.Lreturn:
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
