# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=%rdi, sorted=%rsi, q=%rdx, keys=%rcx, idx=%r8
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # %rdi = n (kept throughout)
        # %rsi = sorted array pointer
        # %rdx = q (query counter)
        # %rcx = keys pointer (advances by 8 each query)
        # %r8  = idx pointer (advances by 8 each query)
        # %r9  = mid
        # %r10 = lo
        # %r11 = hi
        # %rax = key / scratch
.Louter:
        xor     %r10d, %r10d            # lo = 0
        mov     %rdi, %r11              # hi = n
        mov     (%rcx), %rax            # %rax = keys[t]
.Linner:
        cmp     %r11, %r10
        jge     .Ldone                  # while (lo < hi)
        mov     %r11, %r9               # %r9 = hi
        sub     %r10, %r9               # %r9 = hi - lo
        shr     $1, %r9                 # %r9 = (hi - lo) / 2
        add     %r10, %r9               # mid = lo + (hi - lo) / 2
        cmp     %rax, (%rsi,%r9,8)      # sorted[mid] vs key
        jl      .Lgreater               # sorted[mid] < key ?
        mov     %r9, %r11               # hi = mid
        jmp     .Linner
.Lgreater:
        lea     1(%r9), %r10            # lo = mid + 1
        jmp     .Linner
.Ldone:
        mov     %r10, (%r8)             # idx[t] = lo
        add     $8, %r8
        add     $8, %rcx
        dec     %rdx
        jnz     .Louter
        ret
        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
