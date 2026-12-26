# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key: find first position in sorted whose element >= key (or n).

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %rdx          # count of remaining keys (rdx > 0 guaranteed)
.Lper_key:
    movq    (%rcx), %r10        # r10 = key
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n
.Lsearch:
    cmpq    %rax, %r11          # lo < hi ?
    jge     .Lfound
    leaq    (%r11,%rax), %r9
    sarq    $1, %r9             # mid = (lo+hi) >> 1 (arithmetic shift fine: value >= 0)
    cmpq    %r10, (%rsi,%r9,8)  # sorted[mid] < key (signed)?
    jl      .Lgo_right
    movq    %r9, %rax           # hi = mid
    jmp     .Lsearch
.Lgo_right:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Lsearch
.Lfound:
    movq    %r11, (%r8)         # idx[i] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lper_key
    ret
    .size lower_bound, .-lower_bound
