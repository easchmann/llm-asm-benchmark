    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
#
# Branchless base+length binary search per query:
#   base = sorted; len = n
#   while (len > 0) {
#       half  = len >> 1
#       probe = base + half
#       if (*probe < key) { base = probe + 1; len -= half + 1 }
#       else              { len = half }
#   }
#   idx[t] = base - sorted

lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r11              # r11 = sorted
    movq    %rdx, %r14              # r14 = q
    xorl    %r10d, %r10d            # r10 = t

.Lquery_loop:
    movq    (%rcx,%r10,8), %rbx     # rbx = key
    movq    %r11, %rax              # rax = base
    movq    %rdi, %r9               # r9  = len
    testq   %r9, %r9
    jle     .Lstore                 # n <= 0 -> 0

.Lsearch_loop:
    movq    %r9, %rbp
    shrq    $1, %rbp                # rbp = half = len >> 1

    movq    %r9, %r12
    subq    %rbp, %r12
    decq    %r12                    # r12 = len - half - 1   (if key > *probe)

    leaq    8(%rax,%rbp,8), %r13    # r13 = probe + 1        (if key > *probe)

    cmpq    %rbx, -8(%r13)          # *probe  vs  key
    cmovlq  %r13, %rax              # *probe <  key -> base = probe + 1
    cmovlq  %r12, %r9               # *probe <  key -> len  = len - half - 1
    cmovgeq %rbp, %r9               # *probe >= key -> len  = half

    testq   %r9, %r9
    jg      .Lsearch_loop

.Lstore:
    subq    %r11, %rax
    sarq    $3, %rax
    movq    %rax, (%r8,%r10,8)

    incq    %r10
    cmpq    %r14, %r10
    jb      .Lquery_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
