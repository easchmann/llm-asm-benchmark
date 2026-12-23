        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4

#
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx);
#
#   %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
#
# Layout used from here on
#   %rsi   = sorted (fixed)          %xmm4  = n (fixed)
#   %r14   = keys  (walks forward)   %r13   = idx (walks forward)
#   %r15   = number of keys not yet processed
#
# The ordinary branchless binary search keeps [lo, hi] with hi inclusive and
# lo the answer when they meet.  To be able to run four searches at once we
# store "L = lo - 1" instead of lo, so that one step is
#
#       mid = (L + hi + 1) >> 1                   # == (lo + hi) >> 1
#       cmp key, sorted[mid]
#       L  = mid   if key >  sorted[mid]          # == lo = mid + 1
#       hi = mid   if key <= sorted[mid]
#
# and the result of a key is L + 1.  With L = -1 and hi = n-1 initially, mid
# is always inside [0, n-1] (also in the "answer == n" case) and bitlen(n)
# = bsr(n)+1 steps always finish the search.  Remaining steps after the
# search has converged only reproduce the same values, so no masking is
# needed and there is no branch inside the search.
#
# All loads are of sorted[mid], and the four keys are treated concurrently so
# that their cache-miss latencies overlap.  %rdi and %rbp are scratch in a
# step, %r12 holds the step count of the current batch.
#

# One branchless binary-search step.
        .macro  key_step Lr, hr, kr
        leaq    1(\Lr, \hr, 1), %rdi
        shrq    $1, %rdi
        movq    \kr, %rbp
        cmpq    (%rsi, %rdi, 8), %rbp
        cmovg   %rdi, \Lr
        cmovle  %rdi, \hr
        .endm

# Same step plus software prefetch of the two possible next mid points.
        .macro  key_step_pf Lr, hr, kr
        leaq    1(\Lr, \hr, 1), %rdi
        shrq    $1, %rdi
        movq    \kr, %rbp
        cmpq    (%rsi, %rdi, 8), %rbp
        cmovg   %rdi, \Lr
        cmovle  %rdi, \hr
        leaq    1(\Lr, %rdi, 1), %rbp
        shrq    $1, %rbp
        prefetcht0 (%rsi, %rbp, 8)
        leaq    (%rdi, \hr, 1), %rbp
        shrq    $1, %rbp
        prefetcht0 (%rsi, %rbp, 8)
        .endm

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %xmm4           # keep n
        movq    %rcx, %r14            # keys pointer
        movq    %r8,  %r13            # idx pointer
        movq    %rdx, %r15            # keys remaining

        .Lbatch_check:
        cmpq    $4, %r15
        jb      .Ltail
        subq    $4, %r15

        # load the four keys, they live in xmm0..xmm3 for the whole batch
        movq    (%r14),  %xmm0
        movq    8(%r14),  %xmm1
        movq    16(%r14), %xmm2
        movq    24(%r14), %xmm3
        addq    $32, %r14

        # batch setup: L = -1, hi = n-1, steps = bsr(n)+1
        movq    %xmm4, %rdi           # rdi = n
        bsrq    %rdi, %r12
        incl    %r12d                 # r12 = bitlen(n)
        leaq    -1(%rdi), %rbp        # rbp = n-1
        movq    %rbp, %rbx            # hi of key 0
        movq    %rbp, %rdx            # hi of key 1
        movq    %rbp, %r9             # hi of key 2
        movq    %rbp, %r11            # hi of key 3
        movq    $-1, %rax             # L of key 0
        movq    $-1, %rcx             # L of key 1
        movq    $-1, %r8              # L of key 2
        movq    $-1, %r10             # L of key 3

        # prefetching pays off only for bigger arrays
        cmpq    $16384, %rdi
        jae     .Lsearch_pf

        .Lsearch:
        key_step %rax, %rbx, %xmm0
        key_step %rcx, %rdx, %xmm1
        key_step %r8,  %r9,  %xmm2
        key_step %r10, %r11, %xmm3
        decl    %r12d
        jnz     .Lsearch
        jmp     .Lstore

        .Lsearch_pf:
        key_step_pf %rax, %rbx, %xmm0
        key_step_pf %rcx, %rdx, %xmm1
        key_step_pf %r8,  %r9,  %xmm2
        key_step_pf %r10, %r11, %xmm3
        decl    %r12d
        jnz     .Lsearch_pf

        # result of each key is L + 1
        .Lstore:
        leaq    1(%rax),  %rdi
        movq    %rdi, (%r13)
        leaq    1(%rcx),  %rdi
        movq    %rdi, 8(%r13)
        leaq    1(%r8),   %rdi
        movq    %rdi, 16(%r13)
        leaq    1(%r10),  %rdi
        movq    %rdi, 24(%r13)
        addq    $32, %r13
        jmp     .Lbatch_check

        # at most three keys are left here
        .Ltail:
        testq   %r15, %r15
        jz      .Ldone

        movq    %xmm4, %rdi           # rdi = n
        leaq    -1(%rdi), %rax        # rax = n-1
        bsrq    %rdi, %r12
        incl    %r12d                 # r12 = bitlen(n)

        .Ltail_key:
        movq    (%r14), %rdi          # key
        movq    %rax, %rbx            # hi = n-1
        xorl    %ebp, %ebp            # lo = 0
        movl    %r12d, %r10d

        .Ltail_search:
        leaq    (%rbp, %rbx), %rdx
        shrq    $1, %rdx              # mid = (lo+hi) >> 1
        cmpq    (%rsi, %rdx, 8), %rdi # cmp key, sorted[mid]
        leaq    1(%rdx), %r11
        cmovg   %r11, %rbp            # lo = mid + 1 if key > sorted[mid]
        cmovle  %rdx, %rbx            # hi = mid     otherwise
        decl    %r10d
        jnz     .Ltail_search

        movq    %rbp, (%r13)          # answer is lo
        addq    $8, %r14
        addq    $8, %r13
        decq    %r15
        jnz     .Ltail_key

        .Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
