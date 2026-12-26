    .text
    .globl  lower_bound
    .type   lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
//   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
//
// idx[t] = smallest i in [0,n] such that i == n or sorted[i] >= keys[t]
//
// Branchless binary search over the range length:
//   base = 0; len = n
//   while (len != 0) {
//       half = len >> 1
//       mid  = base + half
//       if (sorted[mid] < key) { base = mid + 1; len = len - half - 1 }
//       else                   { len = half }
//   }
//   answer = base
//
// The conditional update is done with cmov, so the only branch in the inner
// loop is the loop-termination test (len != 0), which depends on n only,
// not on the data.

lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        testq   %rdx, %rdx
        jle     .Ldone                  // q <= 0 : nothing to do

        testq   %rdi, %rdi
        jle     .Lall_zero              // n <= 0 : all answers are 0

        xorq    %r9, %r9                // t = 0

        .p2align 4
.Lquery_loop:
        movq    (%rcx,%r9,8), %r10      // key   = keys[t]
        xorl    %eax, %eax              // base  = 0
        movq    %rdi, %r11              // len   = n

        .p2align 4
.Lsearch:
        movq    %r11, %r12              // half  = len
        shrq    $1, %r12                //       = len >> 1
        leaq    (%rax,%r12), %r13       // mid   = base + half
        subq    %r12, %r11              // len - half
        decq    %r11                    // len' (go right) = len - half - 1
        cmpq    %r10, (%rsi,%r13,8)     // sorted[mid] ? key
        leaq    1(%r13), %rbx           // base' (go right) = mid + 1
        cmovgeq %r12, %r11              // sorted[mid] >= key -> len = half
        cmovlq  %rbx, %rax              // sorted[mid] <  key -> base = mid+1
        testq   %r11, %r11
        jnz     .Lsearch

        movq    %rax, (%r8,%r9,8)       // idx[t] = base
        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lquery_loop

        jmp     .Ldone

// n <= 0 : write zeros (defensive; spec guarantees n >= 1)
.Lall_zero:
        xorl    %eax, %eax
        xorq    %r9, %r9
.Lzero_loop:
        movq    %rax, (%r8,%r9,8)
        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lzero_loop

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
