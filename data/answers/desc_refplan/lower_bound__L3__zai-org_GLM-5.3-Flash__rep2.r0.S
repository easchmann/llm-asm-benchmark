# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key (q of them), compute the index of the first element of
# sorted[] that is >= key (n if none) via binary search, store in idx[].

        .text
        .globl lower_bound
        .type  lower_bound, @function

lower_bound:
        # rdx: remaining key count (q)
        # rcx: current key pointer, r8: current idx pointer
        # r10: current key, r11: lo, rax: hi, r9: mid

.Lkey_loop:
        testq   %rdx, %rdx
        je      .Ldone

        movq    (%rcx), %r10        # r10 = key
        xorl    %r11d, %r11d        # lo = 0
        movq    %rdi, %rax          # hi = n

.Lsearch_loop:
        cmpq    %rax, %r11          # lo < hi ?
        jge     .Lstore
        # mid = (lo + hi) >> 1 (unsigned shift; sum >= 0 and fits in 63 bits)
        leaq    (%r11,%rax), %r9
        shrq    $1, %r9
        cmpq    %r10, (%rsi,%r9,8)  # sorted[mid] < key ? (signed)
        jl      .Lgo_right
        movq    %r9, %rax           # sorted[mid] >= key: hi = mid
        jmp     .Lsearch_loop
.Lgo_right:
        leaq    1(%r9), %r11        # lo = mid + 1
        jmp     .Lsearch_loop

.Lstore:
        movq    %r11, (%r8)         # idx[i] = lo
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jmp     .Lkey_loop

.Ldone:
        ret
        .size   lower_bound, . - lower_bound
