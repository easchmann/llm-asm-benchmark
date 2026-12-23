# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=rdi, sorted=rsi, q=rdx, keys=rcx, idx=r8
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # rdi = n (kept throughout)
        # rsi = sorted array pointer
        # rdx = q (query counter)
        # rcx = keys pointer (advances by 8 each query)
        # r8  = idx pointer (advances by 8 each query)
        # r9  = mid
        # r10 = lo
        # r11 = hi
        # rax = key / sorted[mid] scratch
.Louter:
        xor     r10d, r10d              # lo = 0
        mov     r11, rdi                # hi = n
        mov     rax, [rcx]              # rax = keys[t]
.Linner:
        cmp     r10, r11
        jge     .Ldone                  # while (lo < hi)
        lea     r9,  [r11]              # r9 = hi
        sub     r9,  r10                # r9 = hi - lo
        shr     r9,  1                  # r9 = (hi - lo) / 2
        add     r9,  r10                # mid = lo + (hi - lo) / 2
        cmp     qword ptr [rsi + r9*8], rax
        jl      .Lgreater               # sorted[mid] < key ?
        mov     r11, r9                 # hi = mid
        jmp     .Linner
.Lgreater:
        lea     r10, [r9 + 1]           # lo = mid + 1
        jmp     .Linner
.Ldone:
        mov     [r8], r10               # idx[t] = lo
        add     r8,  8
        add     rcx, 8
        dec     rdx
        jnz     .Louter
        ret
        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
