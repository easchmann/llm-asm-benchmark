# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t: idx[t] = smallest i in 0..n with (i == n || sorted[i] >= keys[t]),
# i.e. a standard lower bound. Implemented as a branchless binary search per query:
#
#   base = 0; len = n
#   while (len > 1) {
#       half = len / 2;
#       if (sorted[base + half - 1] < key) base += half;
#       len -= half;
#   }
#   idx = base + (sorted[base] < key);
#
# All comparisons are signed (values are C long). Only the loop condition uses
# branches; index updates are done with conditional moves.
#
# System V AMD64 registers:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Scratch (caller-saved): rax, rcx, rdx, rsi, rdi, r9, r10, r11
# rbx is callee-saved, so it is pushed/popped (holds keys end pointer).

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    pushq %rbx
    movq  %rdi, %r9                 # r9  = n (constant across queries)
    movq  %rsi, %r10                # r10 = sorted base (constant across queries)
    leaq  (%rcx,%rdx,8), %rbx       # rbx = keys + q  (one-past-end)

.Louter:
    cmpq  %rbx, %rcx                # all queries processed?
    je    .Ldone

    movq  (%rcx), %rax              # rax = key = keys[t]
    addq  $8, %rcx                  # advance keys pointer
    xorl  %edi, %edi                # rdi = base = 0
    movq  %r9, %rsi                 # rsi = len = n

.Linner:
    cmpq  $1, %rsi                  # while (len > 1)
    jbe   .Linner_done

    movq  %rsi, %r11
    shrq  $1, %r11                  # r11 = half = len / 2

    # address of sorted[base + half - 1]
    leaq  (%r10,%rdi,8), %rdx       # rdx = sorted + 8*base
    leaq  -8(%rdx,%r11,8), %rdx     # rdx = sorted + 8*(base + half) - 8

    cmpq  %rax, (%rdx)              # compare sorted[base+half-1] (signed) with key
    leaq  (%rdi,%r11), %rdx         # rdx = base + half
    cmovl %rdx, %rdi                # if sorted[base+half-1] < key: base += half

    subq  %r11, %rsi                # len -= half
    jmp   .Linner

.Linner_done:
    # result = base + (sorted[base] < key)
    movq  (%r10,%rdi,8), %r11       # r11 = sorted[base]
    leaq  1(%rdi), %rdx             # rdx = base + 1
    cmpq  %rax, %r11                # signed compare sorted[base] with key
    cmovl %rdx, %rdi                # if sorted[base] < key: base += 1

    movq  %rdi, (%r8)               # idx[t] = base
    addq  $8, %r8                   # advance idx pointer
    jmp   .Louter

.Ldone:
    popq  %rbx
    ret
    .size lower_bound, .-lower_bound
