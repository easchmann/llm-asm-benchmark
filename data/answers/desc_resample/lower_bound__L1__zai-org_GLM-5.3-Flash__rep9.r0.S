# lower_bound: for each query t in 0..q-1, idx[t] = smallest i in 0..n
#   such that i == n or sorted[i] >= keys[t].
# Uses a standard scalar binary search per query.
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
    testq   %rdx, %rdx              # q >= 1 per contract, but guard anyway
    je      .Ldone

.Lquery_loop:
    movq    (%rcx), %r9             # r9 = key = keys[t]
    addq    $8, %rcx                # advance keys pointer
    xorl    %r10d, %r10d            # r10 = lo = 0
    movq    %rdi, %r11              # r11 = hi = n

.Lbin_search:
    cmpq    %r11, %r10              # lo < hi ?
    jae     .Lemit                  # lo >= hi -> lo is the answer
    movq    %r11, %rax
    subq    %r10, %rax              # rax = hi - lo (avoids lo+hi overflow)
    shrq    $1, %rax
    addq    %r10, %rax              # rax = mid = lo + (hi - lo) / 2
    cmpq    %r9, (%rsi,%rax,8)      # compare sorted[mid] with key (signed)
    jl      .Lgo_right              # sorted[mid] < key  -> lo = mid + 1
    movq    %rax, %r11              # sorted[mid] >= key -> hi = mid
    jmp     .Lbin_search

.Lgo_right:
    leaq    1(%rax), %r10           # lo = mid + 1
    jmp     .Lbin_search

.Lemit:
    movq    %r10, (%r8)             # idx[t] = lo
    addq    $8, %r8                 # advance idx pointer
    decq    %rdx
    jne     .Lquery_loop

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
