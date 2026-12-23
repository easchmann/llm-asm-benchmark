.text
.globl lower_bound
.type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    test    %rdx, %rdx
    jle     .Lret

    xor     %r9, %r9            # t = 0

.Lt_loop:
    cmp     %r9, %rdx
    jge     .Lret

    mov     (%rcx,%r9,8), %rax  # key = keys[t]

    xor     %r10, %r10          # lo = 0
    mov     %rdi, %r11          # hi = n

.Lbs_loop:
    cmp     %r10, %r11
    jge     .Lbs_done

    mov     %r10, %r12
    add     %r11, %r12
    shr     $1, %r12            # mid = (lo+hi)/2

    mov     (%rsi,%r12,8), %r13 # sorted[mid]
    cmp     %rax, %r13
    jl      .Lbs_lt

    mov     %r12, %r11          # hi = mid
    jmp     .Lbs_loop

.Lbs_lt:
    lea     1(%r12), %r10       # lo = mid + 1
    jmp     .Lbs_loop

.Lbs_done:
    mov     %r10, (%r8,%r9,8)   # idx[t] = lo

    inc     %r9
    jmp     .Lt_loop

.Lret:
    ret

.size lower_bound,.-lower_bound
