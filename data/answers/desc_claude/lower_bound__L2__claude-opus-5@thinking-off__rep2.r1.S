    .text
    .globl  lower_bound
    .type   lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
//   rdi = n
//   rsi = sorted
//   rdx = q
//   rcx = keys
//   r8  = idx
//
// For each t: idx[t] = min index i in 0..n such that i == n or sorted[i] >= keys[t]
//
// Branchless binary search on a half-open range (base, len):
//   base = 0, len = n
//   while len > 0:
//       half = len >> 1
//       probe = base + half
//       if sorted[probe] < key:  base = probe + 1; len = len - half - 1
//       otherwise:               len = half
//   result = base

lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  // q <= 0: nothing to do (spec says q >= 1)

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r9               // r9 = n
    xorq    %r10, %r10              // r10 = t = 0

.Lquery_loop:
    movq    (%rcx,%r10,8), %r11     // key = keys[t]
    xorq    %rax, %rax              // base = 0
    movq    %r9, %rbx               // len  = n

    testq   %rbx, %rbx
    jle     .Lstore                 // n <= 0 -> result 0

.Lsearch_loop:
    movq    %rbx, %rbp
    shrq    $1, %rbp                // half = len >> 1
    leaq    (%rax,%rbp), %r12       // probe = base + half
    leaq    1(%r12), %r13           // probe + 1  (candidate base)
    movq    %rbx, %r14
    subq    %rbp, %r14
    decq    %r14                    // len - half - 1 (candidate len)

    cmpq    %r11, (%rsi,%r12,8)     // compare sorted[probe] with key
    cmovl   %r13, %rax              // if sorted[probe] <  key: base = probe+1
    cmovl   %r14, %rbx              //                          len  = len-half-1
    cmovge  %rbp, %rbx              // otherwise:               len  = half

    testq   %rbx, %rbx
    jg      .Lsearch_loop

.Lstore:
    movq    %rax, (%r8,%r10,8)      // idx[t] = base
    incq    %r10
    cmpq    %rdx, %r10
    jl      .Lquery_loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
