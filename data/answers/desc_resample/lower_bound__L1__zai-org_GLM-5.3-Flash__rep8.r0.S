# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 args:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each query t in [0, q):
#   idx[t] = smallest i in [0, n] with (i == n or sorted[i] >= keys[t])
#
# Implemented as a classic binary search per query:
#   lo = 0, hi = n
#   while lo < hi:
#       mid = (lo + hi) / 2
#       if sorted[mid] >= key: hi = mid
#       else:                  lo = mid + 1
#   idx[t] = lo

        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        push    %r12                    # callee-saved register used for mid

        xor     %r9d, %r9d              # t = 0 (query index)

.Lquery_loop:
        cmp     %rdx, %r9               # t vs q
        jae     .Ldone                  # t >= q -> finished
        mov     (%rcx,%r9,8), %r10      # key = keys[t]

        xor     %eax, %eax              # lo = 0
        mov     %rdi, %r11              # hi = n

.Lbin_loop:
        cmp     %r11, %rax              # lo vs hi
        jae     .Lstore                 # lo >= hi -> lo is the answer

        lea     (%rax,%r11), %r12       # mid = lo + hi
        shr     $1, %r12                # mid /= 2

        cmp     %r10, (%rsi,%r12,8)     # compare sorted[mid] with key
        jge     .Ltake_high             # sorted[mid] >= key -> hi = mid

        # sorted[mid] < key -> lo = mid + 1
        lea     1(%r12), %rax
        jmp     .Lbin_loop

.Ltake_high:
        mov     %r12, %r11              # hi = mid
        jmp     .Lbin_loop

.Lstore:
        mov     %rax, (%r8,%r9,8)       # idx[t] = lo
        inc     %r9                     # t++
        jmp     .Lquery_loop

.Ldone:
        pop     %r12
        ret

        .size   lower_bound, .-lower_bound
