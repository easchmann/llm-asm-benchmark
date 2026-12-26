# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each query key, binary search for the first index where sorted[index] >= key.
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl lower_bound
    .type   lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push    %rbx
    mov     %rdx, %rbx          # rbx = q (remaining queries)
    mov     %rcx, %r9           # r9 = walking pointer into keys

.Lquery_loop:
    test    %rbx, %rbx
    je      .Ldone
    dec     %rbx

    mov     (%r9), %rcx         # rcx = keys[t]
    add     $8, %r9
    xor     %r10d, %r10d        # r10 = lo = 0
    mov     %rdi, %r11          # r11 = hi = n

.Lsearch_loop:
    cmp     %r11, %r10
    jge     .Lstore             # while (lo < hi)

    mov     %r11, %rax
    sub     %r10, %rax
    shr     $1, %rax
    add     %r10, %rax          # rax = mid = lo + (hi - lo) / 2

    mov     (%rsi,%rax,8), %rdx # rdx = sorted[mid]
    cmp     %rcx, %rdx          # sorted[mid] vs keys[t]
    jl      .Lgo_right

    mov     %rax, %r11          # sorted[mid] >= key -> hi = mid
    jmp     .Lsearch_loop

.Lgo_right:
    lea     1(%rax), %r10       # sorted[mid] < key  -> lo = mid + 1
    jmp     .Lsearch_loop

.Lstore:
    mov     %r10, (%r8)         # idx[t] = lo
    add     $8, %r8
    jmp     .Lquery_loop

.Ldone:
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound
