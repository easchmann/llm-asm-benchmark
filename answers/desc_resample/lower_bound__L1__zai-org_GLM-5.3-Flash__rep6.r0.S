# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query t: idx[t] = smallest i in 0..n with (i == n or sorted[i] >= keys[t])
# Implemented with a standard binary search (lower_bound):
#   lo = 0, hi = n
#   while lo < hi:
#       mid = (lo + hi) / 2
#       if sorted[mid] < key: lo = mid + 1
#       else:                 hi = mid
#   result = lo

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %rbx
    mov     %rsi, %rbx              # %rbx = sorted base pointer

    xor     %r9, %r9                # t = 0
    test    %rdx, %rdx
    je      .Ldone

.Lquery_loop:
    mov     (%rcx,%r9,8), %r10      # key = keys[t]

    xor     %r11, %r11              # lo = 0
    mov     %rdi, %rax              # hi = n

.Lbinsearch:
    cmp     %rax, %r11
    jae     .Lfound                 # lo >= hi -> done, result = lo

    mov     %r11, %rsi
    add     %rax, %rsi
    shr     $1, %rsi                # mid = (lo + hi) / 2

    cmp     %r10, (%rbx,%rsi,8)     # compare sorted[mid] with key
    jge     .Lgo_hi                 # sorted[mid] >= key -> hi = mid
    lea     1(%rsi), %r11           # sorted[mid] <  key -> lo = mid + 1
    jmp     .Lbinsearch

.Lgo_hi:
    mov     %rsi, %rax              # hi = mid
    jmp     .Lbinsearch

.Lfound:
    mov     %r11, (%r8,%r9,8)       # idx[t] = lo
    inc     %r9
    cmp     %rdx, %r9
    jb      .Lquery_loop

.Ldone:
    pop     %rbx
    ret

    .size   lower_bound, . - lower_bound

    .section .note.GNU-stack,"",@progbits
