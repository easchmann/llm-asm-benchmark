# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push    %rbx
    xor     %ebx, %ebx          # t = 0
    jmp     .Lcheck

.Lquery_loop:
    xor     %r10d, %r10d        # lo = 0
    mov     %rdi, %r11          # hi = n
    mov     (%rcx,%rbx,8), %r9  # key = keys[t]

.Lsearch:
    cmp     %r11, %r10
    jae     .Lfound             # while (lo < hi)
    mov     %r11, %rax
    sub     %r10, %rax
    shr     %rax, 1
    add     %r10, %rax          # mid = lo + (hi - lo) / 2
    cmp     %r9, (%rsi,%rax,8)  # compare sorted[mid] with key
    jl      .Lgoleft            # sorted[mid] < key ?
    mov     %rax, %r11          # hi = mid
    jmp     .Lsearch
.Lgoleft:
    lea     1(%rax), %r10       # lo = mid + 1
    jmp     .Lsearch

.Lfound:
    mov     %r10, (%r8,%rbx,8)  # idx[t] = lo
    inc     %rbx

.Lcheck:
    cmp     %rdx, %rbx
    jl      .Lquery_loop        # t < q ?

    pop     %rbx
    ret
    .size lower_bound, .-lower_bound
