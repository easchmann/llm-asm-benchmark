# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n such that (i == n || sorted[i] >= keys[t])
# GNU assembler, AT&T syntax, System V x86-64, Linux.

        .text
        .globl  lower_bound
        .type   lower_bound, @function

# Register usage (System V):
#   rdi = n
#   rsi = sorted
#   rdx = q            -> saved into rbx
#   rcx = keys
#   r8  = idx
#   r9  = t (query loop counter)
#   r10 = keys[t] (current key)
#   rax = lo
#   r11 = hi
#   rdx = mid (scratch)
#   rbx = q (callee-saved, pushed/popped)
lower_bound:
        pushq   %rbx
        movq    %rdx, %rbx              # rbx = q
        xorl    %r9d, %r9d              # t = 0

.Lquery_loop:
        movq    (%rcx,%r9,8), %r10      # r10 = keys[t]
        xorl    %eax, %eax              # lo = 0
        movq    %rdi, %r11              # hi = n

        # Invariant: sorted[lo-1] < key and sorted[hi] >= key
        # (vacuously true outside array bounds), so answer is lo
        # once lo == hi, or sorted[lo] >= key.
.Lbinsearch:
        cmpq    %rax, %r11              # hi vs lo
        jbe     .Lstore                 # if hi <= lo, done -> answer = lo

        leaq    (%rax,%r11), %rdx       # mid = lo + hi
        shrq    $1, %rdx                # mid = (lo + hi) / 2

        cmpq    (%rsi,%rdx,8), %r10     # compare key with sorted[mid]
        jg      .Lmove_lo               # key > sorted[mid] -> lo = mid + 1

        # key <= sorted[mid]: hi = mid (sorted[mid] >= key keeps invariant)
        movq    %rdx, %r11
        jmp     .Lbinsearch

.Lmove_lo:
        leaq    1(%rdx), %rax           # lo = mid + 1
        jmp     .Lbinsearch

.Lstore:
        movq    %rax, (%r8,%r9,8)       # idx[t] = lo
        incq    %r9                     # t++
        cmpq    %rbx, %r9               # t vs q
        jb      .Lquery_loop            # q >= 1, loop while t < q

        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
