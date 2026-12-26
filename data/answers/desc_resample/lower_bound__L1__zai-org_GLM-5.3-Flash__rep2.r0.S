# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n such that i == n or sorted[i] >= keys[t]
#
# Performed with a standard half-open binary search per query:
#   lo = 0, hi = n
#   while lo < hi:
#       mid = lo + (hi - lo) / 2
#       if sorted[mid] < key: lo = mid + 1
#       else:                 hi = mid
#   answer = lo
#
# GNU assembler, AT&T syntax, System V ABI.
# Args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    .text
    .globl lower_bound
lower_bound:
    push    %rbx                    # callee-saved, will hold the current key
    push    %r12                    # callee-saved, will hold hi

    xor     %r9, %r9                # r9 = t = 0 (caller-saved scratch)

.Lquery_loop:
    cmp     %rdx, %r9               # t vs q (signed)
    jge     .Ldone
    mov     (%rcx,%r9,8), %rbx      # rbx = keys[t]

    xor     %r11, %r11              # r11 = lo = 0
    mov     %rdi, %r12              # r12 = hi = n

.Lbin_search:
    cmp     %r12, %r11              # lo - hi
    jge     .Lstore                 # lo >= hi -> lo is the answer

    # mid = lo + (hi - lo) / 2   (avoids any overflow concern of lo+hi)
    mov     %r12, %rax              # rax = hi
    sub     %r11, %rax              # rax = hi - lo
    shr     $1, %rax                # rax = (hi - lo) / 2
    add     %r11, %rax              # rax = mid

    cmp     %rbx, (%rsi,%rax,8)     # sorted[mid] - key
    jl      .Lgo_right              # sorted[mid] < key -> go right

    mov     %rax, %r12              # hi = mid
    jmp     .Lbin_search

.Lgo_right:
    lea     1(%rax), %r11           # lo = mid + 1
    jmp     .Lbin_search

.Lstore:
    mov     %r11, (%r8,%r9,8)       # idx[t] = lo
    inc     %r9                     # t++
    jmp     .Lquery_loop

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   lower_bound, .-lower_bound
    .type   lower_bound, @function
