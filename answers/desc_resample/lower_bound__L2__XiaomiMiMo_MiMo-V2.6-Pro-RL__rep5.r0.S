# lower_bound(n, sorted, q, keys, idx)
#
#   idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }   for 0 <= t < q
#
# System V AMD64 ABI:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Algorithm: branchless binary search per query.
#   base  = pointer into sortwindow, len = window length
#   invariant: answer is inside [base, base+len)
#   step (len > 1): half = len >> 1
#       base += (base[half-1] < key) ? half.elements : 0
#       len  -= half          # len becomes ceil(len/2)
#   tail (len == 1): idx = (base - sorted)/8 + (base[0] < key)

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              # rbx = n
        movq    %rdx, %r12              # r12 = q  (loop counter)
        movq    %rcx, %r13              # r13 = keys  (read cursor)
        movq    %r8,  %r14              # r14 = idx   (write cursor)
        xorl    %r10d, %r10d            # r10 = 0

.Lnext_key:
        movq    (%r13), %r9             # r9  = key
        addq    $8, %r13

        movq    %rsi, %rdi              # rdi = base  = sorted
        movq    %rbx, %r11              # r11 = len   = n

        cmpq    $2, %r11
        jb      .Lbs_done               # n == 1 -> no loop iteration

        .p2align 4
.Lbs_loop:
        movq    %r11, %rax              # rax = len
        shrq    %rax                    # rax = half = len >> 1   (> 0)
        movq    -8(%rdi,%rax,8), %rcx   # rcx = base[half-1]
        leaq    (,%rax,8), %rdx         # rdx = 8 * half (byte offset)
        cmpq    %r9, %rcx               # base[half-1] ? key      (signed)
        cmovge  %r10, %rdx              # advance only if base[half-1] < key
        addq    %rdx, %rdi              # base += 0 or half elements
        subq    %rax, %r11              # len  -= half  ==  ceil(len/2)
        cmpq    $2, %r11
        jae     .Lbs_loop

.Lbs_done:
        movq    (%rdi), %rcx            # rcx = base[0]
        leaq    8(%rdi), %rdx           # rdx = base + 1 element
        cmpq    %r9, %rcx               # base[0] ? key           (signed)
        cmovl   %rdx, %rdi              # base += 1 if base[0] < key

        subq    %rsi, %rdi              # byte offset
        shrq    $3, %rdi                # element index = result
        movq    %rdi, (%r14)
        addq    $8, %r14

        decq    %r12
        jnz     .Lnext_key

        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
