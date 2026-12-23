.text
.globl lower_bound
.type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push    %r12
    push    %r13

    test    %rdx, %rdx
    jz      .Lret

    xor     %r9, %r9            # t = 0

.Lt_loop:
    cmp     %rdx, %r9           # r9 - rdx
    jge     .Lret               # if t >= q, done

    mov     (%rcx,%r9,8), %rax  # key = keys[t]

    xor     %r10, %r10          # lo = 0
    mov     %rdi, %r11          # hi = n

.Lbs_loop:
    cmp     %r11, %r10          # lo - hi
    jge     .Lbs_done           # if lo >= hi, done

    mov     %r10, %r12
    add     %r11, %r12
    shr     $1, %r12            # mid = (lo+hi)/2

    mov     (%rsi,%r12,8), %r13 # sorted[mid]
    cmp     %rax, %r13          # sorted[mid] - key
    jl      .Lbs_lt             # if sorted[mid] < key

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
    pop     %r13
    pop     %r12
    ret

.size lower_bound,.-lower_bound
