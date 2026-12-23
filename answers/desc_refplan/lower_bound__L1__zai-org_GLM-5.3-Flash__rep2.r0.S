# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n = rdi, sorted = rsi, q = rdx, keys = rcx, idx = r8

        .text
        .globl lower_bound
        .type  lower_bound, @function
lower_bound:
        # rdx = number of queries remaining
.Lkey_loop:
        test  %rdx, %rdx
        jz    .Ldone

        mov   (%rcx), %r10          # r10 = key
        xor   %r11, %r11            # lo = 0
        mov   %rdi, %rax            # hi = n

.Lsearch_loop:
        cmp   %rax, %r11
        jae   .Lstore               # while (lo < hi)
        # mid = (lo + hi) >> 1 ; r11+rax <= 2n <= 2^63, no signed overflow
        lea   (%r11,%rax), %r9
        sar   $1, %r9               # arithmetic shift is fine: value >= 0
        cmp   %r10, (%rsi,%r9,8)    # sorted[mid] vs key (signed)
        jl    .Lgo_lo
        # sorted[mid] >= key -> hi = mid
        mov   %r9, %rax
        jmp   .Lsearch_loop
.Lgo_lo:
        # sorted[mid] < key -> lo = mid + 1
        lea   1(%r9), %r11
        jmp   .Lsearch_loop

.Lstore:
        mov   %r11, (%r8)           # idx[t] = lo
        add   $8, %rcx
        add   $8, %r8
        dec   %rdx
        jmp   .Lkey_loop

.Ldone:
        ret
        .size lower_bound, .-lower_bound
