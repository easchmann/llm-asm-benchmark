# ----------------------------------------------------------------------
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx);
#
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Concept:
#   for each key:  lo = 0, hi = n;
#                  while (lo < hi) { mid = lo + (hi-lo)/2;
#                                    if (sorted[mid] < key) lo = mid+1; else hi = mid; }
#                  idx[t] = lo;
#
# Implementation notes
#   * The inner comparison is done with cmov, so the binary search has no
#     data dependent branches at all (only one predictable loop branch).
#   * Two independent queries are searched in lockstep in the same loop;
#     their dependency chains (mid -> address -> load -> compare -> cmov)
#     overlap, hiding most of the load latency.
#   * Every query in a group runs floor(log2(n)) + 1 steps, which is always
#     sufficient (after s steps the interval length is <= floor(n / 2^s),
#     hence 0 after floor(log2(n)) + 1 steps).  A query that finished early
#     keeps its state unchanged in the extra steps, because the probe index
#     is clamped to n-1 and the comparisons then only ever re-derive the
#     same lo/hi.  Consequently all loads stay inside sorted[0..n-1].
#   * For an odd number of queries the last query is searched twice: the
#     second slot simply holds a copy of the last key, and the duplicate
#     result is stored into idx[t] again.  Nothing outside idx[0..q-1] is
#     written and no out of bounds read occurs.
# ----------------------------------------------------------------------
        .text

        .macro BSTEP lo, hi, key
            movq    \hi, %rax             # rax = hi
            subq    \lo, %rax             # hi - lo
            shrq    $1, %rax
            addq    \lo, %rax             # rax = mid = lo + (hi - lo)/2
            cmpq    %rax, %rcx
            cmovl   %rcx, %rax            # rax = min(mid, n-1)  (in bounds)
            cmpq    \key, (%rdi,%rax,8)   # sorted[mid] ? key
            leaq    1(%rax), %r13         # r13 = mid + 1
            cmovl   %r13, \lo             # sorted[mid] <  key  -> lo = mid+1
            cmovge  %rax, \hi             # sorted[mid] >= key  -> hi = mid
        .endm

        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Fixed register assignment for the whole function.
        movq    %rdx, %r14              # r14 = remaining query count
        movq    %rdi, %r13              # r13 = n (temporary during setup)
        movq    %rsi, %rdi              # rdi = sorted  (fixed)
        movq    %rcx, %rsi              # rsi = keys    (advances)
        movq    %r8, %rdx               # rdx = idx     (advances)
        leaq    -1(%r13), %rcx          # rcx = n - 1   (clamp for mid)
        bsrq    %r13, %r8               # r8  = floor(log2(n))
        incq    %r8                     # r8  = floor(log2(n)) + 1 = max steps

        .p2align 4
.Lgroup:
        # Fetch the keys of the (at most two) queries of this group.
        movq    (%rsi), %r11            # r11 = key A
        addq    $8, %rsi
        movq    %r11, %r12              # key B default = key A (odd tail)
        cmpq    $1, %r14
        je      .Lkeys_ok
        movq    (%rsi), %r12            # r12 = key B
        addq    $8, %rsi
.Lkeys_ok:
        xorl    %r9d, %r9d              # lo A = 0
        xorl    %ebx, %ebx              # lo B = 0
        leaq    1(%rcx), %r10           # hi A = n
        movq    %r10, %rbp              # hi B = n
        movq    %r8, %r15               # step counter

        .p2align 4
.Lsearch:
        BSTEP   %r9, %r10, %r11         # query A
        BSTEP   %rbx, %rbp, %r12        # query B
        decq    %r15
        jnz     .Lsearch

        # idx[t] = lo A ; idx[t+1] = lo B
        # (if only one query is left the duplicate writes idx[t] again)
        movq    %r9, (%rdx)
        leaq    8(%rdx), %r13
        cmpq    $1, %r14
        cmove   %rdx, %r13
        movq    %rbx, (%r13)

        addq    $16, %rdx
        subq    $2, %r14
        jg      .Lgroup

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
