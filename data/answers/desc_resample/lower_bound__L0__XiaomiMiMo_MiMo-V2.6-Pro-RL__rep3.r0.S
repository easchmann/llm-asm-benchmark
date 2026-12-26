        .text
        .globl  lower_bound
        .type   lower_bound, @function

# ---------------------------------------------------------------------------
# One binary-search step for a single query.
#
#   lo/hi : registers holding the current range [lo, hi)   (0 <= lo <= hi <= n)
#   key   : register holding keys[t]
#
#   Uses %rax and %rcx as scratch, %rsi must point to 'sorted'.
#
#   mid  = lo + (hi - lo)/2  == (lo + hi) / 2      (computed as unsigned shift:
#          lo + hi <= 2*n <= 2^64-2, so the 64 bit sum is exact and 'shr' is
#          a correct division by two)
#   if (sorted[mid] < key) lo = mid + 1; else hi = mid;
# ---------------------------------------------------------------------------
        .macro  LB_STEP lo, hi, key
        leaq    (\lo,\hi,1), %rax       # lo + hi
        shrq    %rax                    # mid = (lo + hi) / 2
        cmpq    \key, (%rsi,%rax,8)     # flags = sorted[mid] - key
        leaq    1(%rax), %rcx           # mid + 1
        cmovl   %rcx, \lo               # sorted[mid] <  key -> lo = mid + 1
        cmovge  %rax, \hi               # sorted[mid] >= key -> hi = mid
        .endm

# ---------------------------------------------------------------------------
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx);
#
#   %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
#
# Four queries are searched in parallel (interleaved) so that the load latency
# chains of the individual searches overlap.  For every query the number of
# iterations of the loop "while (lo < hi)" is at most floor(log2(n)) + 1, and
# after floor(log2(n)) iterations the range contains at most one element.
# Therefore we run floor(log2(n)) loop iterations unconditionally (they always
# have lo < hi, hence all accesses are inside [0,n-1]) and afterwards at most
# one extra step, guarded by "lo < hi".
# ---------------------------------------------------------------------------

lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        # stack frame
        #   0(%rsp) = keys cursor
        #   8(%rsp) = idx cursor
        #  16(%rsp) = number of remaining groups of 4 queries
        #  24(%rsp) = number of remaining tail queries (q & 3)
        #  32(%rsp) = n
        #  40(%rsp) = inner loop counter (floor(log2 n))
        movq    %rcx, (%rsp)            # keys cursor
        movq    %r8, 8(%rsp)            # idx cursor
        movq    %rdi, 32(%rsp)          # n

        movq    %rdx, %rax
        movq    %rdx, %rcx
        shrq    $2, %rax                # groups = q / 4
        andq    $3, %rcx                # tail   = q % 4
        movq    %rax, 16(%rsp)
        movq    %rcx, 24(%rsp)

        testq   %rax, %rax
        je      .Ltail

        .p2align 4
# ---- process 4 queries at a time -----------------------------------------
.Lgroup:
        movq    32(%rsp), %rax          # rax = n
        bsrq    %rax, %rcx              # rcx = floor(log2 n)   (n >= 1)
        movq    %rcx, 40(%rsp)          # inner loop counter

        # hi = n, lo = 0 for all four searches
        movq    %rax, %r13              # hi0
        movq    %rax, %rbx              # hi1
        movq    %rax, %r9               # hi2
        movq    %rax, %rdi              # hi3
        xorl    %r12d, %r12d            # lo0 = 0
        xorl    %r15d, %r15d            # lo1 = 0
        xorl    %r8d, %r8d              # lo2 = 0
        xorl    %r11d, %r11d            # lo3 = 0

        # load four keys
        movq    (%rsp), %rax
        movq    0(%rax), %r14           # key0
        movq    8(%rax), %rbp           # key1
        movq    16(%rax), %r10          # key2
        movq    24(%rax), %rdx          # key3
        addq    $32, (%rsp)

        .p2align 4
.Linner:
        LB_STEP %r12, %r13, %r14       # search 0
        LB_STEP %r15, %rbx, %rbp       # search 1
        LB_STEP %r8,  %r9,  %r10       # search 2
        LB_STEP %r11, %rdi, %rdx       # search 3
        decq    40(%rsp)
        jg      .Linner                 # runs max(floor(log2 n),1) times

        # at most one final, guarded step per query (counter is 0 only for n==1,
        # where the single step above already resolved the search)
        cmpq    %r13, %r12             # lo0 < hi0 ?
        jge     .Ls0
        LB_STEP %r12, %r13, %r14
.Ls0:
        cmpq    %rbx, %r15
        jge     .Ls1
        LB_STEP %r15, %rbx, %rbp
.Ls1:
        cmpq    %r9, %r8
        jge     .Ls2
        LB_STEP %r8,  %r9,  %r10
.Ls2:
        cmpq    %rdi, %r11
        jge     .Ls3
        LB_STEP %r11, %rdi, %rdx
.Ls3:
        # store the four results (idx[t] = lo)
        movq    8(%rsp), %rax
        movq    %r12, 0(%rax)
        movq    %r15, 8(%rax)
        movq    %r8, 16(%rax)
        movq    %r11, 24(%rax)
        addq    $32, 8(%rsp)

        decq    16(%rsp)
        jnz     .Lgroup

# ---- remaining queries (0..3) --------------------------------------------
.Ltail:
        cmpq    $0, 24(%rsp)
        je      .Ldone

        .p2align 4
.Ltail_loop:
        movq    (%rsp), %rax
        movq    (%rax), %r10            # key
        addq    $8, (%rsp)
        xorl    %r11d, %r11d            # lo = 0
        movq    32(%rsp), %rdx          # hi = n
        .p2align 4
.Ltail_step:
        LB_STEP %r11, %rdx, %r10
        cmpq    %rdx, %r11              # lo - hi
        jb      .Ltail_step             # while (lo < hi)
        movq    8(%rsp), %rax
        movq    %r11, (%rax)            # idx[t] = lo
        addq    $8, 8(%rsp)
        decq    24(%rsp)
        jnz     .Ltail_loop

.Ldone:
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
