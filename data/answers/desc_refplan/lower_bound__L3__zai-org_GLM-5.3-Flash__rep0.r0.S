# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n -> rdi, sorted -> rsi, q -> rdx, keys -> rcx, idx -> r8

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdx = number of remaining keys
.Lkey_loop:
    test  %rdx, %rdx
    jz    .Ldone

    movq  (%rcx), %r10        # r10 = key
    xorl  %r11d, %r11d        # lo = 0
    movq  %rdi, %rax          # hi = n

.Lsearch_loop:
    cmpq  %rax, %r11
    jae   .Lstore             # while (lo < hi)

    # mid = (lo + hi) >> 1  (lo + hi <= 2n-1, no overflow for realistic n;
    # use lea to compute lo+hi, then shr)
    leaq  (%r11,%rax), %r9
    shrq  $1, %r9             # logical shift: lo+hi >= 0, so same as arithmetic

    # compare sorted[mid] < key (signed)
    cmpq  %r10, (%rsi,%r9,8)
    jge   .Lkeep_hi           # sorted[mid] >= key -> hi = mid
    leaq  1(%r9), %r11        # sorted[mid] < key  -> lo = mid + 1
    jmp   .Lsearch_loop

.Lkeep_hi:
    movq  %r9, %rax           # hi = mid
    jmp   .Lsearch_loop

.Lstore:
    movq  %r11, (%r8)         # idx[i] = lo
    addq  $8, %rcx
    addq  $8, %r8
    subq  $1, %rdx
    jmp   .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
