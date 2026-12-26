.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in [0, q): idx[t] = smallest i in [0, n] such that i == n or sorted[i] >= keys[t]
# Implemented via classic binary search per query.

lower_bound:
    push    %r12
    push    %r13

    xor     %r9, %r9              # t = 0

.Lloop_t:
    cmp     %rdx, %r9
    jge     .Ldone

    mov     (%rcx,%r9,8), %rax    # key = keys[t]

    xor     %r10, %r10            # lo = 0
    mov     %rdi, %r11            # hi = n

.Lbsearch:
    cmp     %r11, %r10
    jge     .Lstore

    mov     %r10, %r12
    add     %r11, %r12
    shr     $1, %r12              # mid = (lo + hi) / 2

    mov     (%rsi,%r12,8), %r13   # sorted[mid]
    cmp     %rax, %r13
    jl      .Lmove_lo

    mov     %r12, %r11            # hi = mid
    jmp     .Lbsearch

.Lmove_lo:
    lea     1(%r12), %r10         # lo = mid + 1
    jmp     .Lbsearch

.Lstore:
    mov     %r10, (%r8,%r9,8)     # idx[t] = lo

    inc     %r9
    jmp     .Lloop_t

.Ldone:
    pop     %r13
    pop     %r12
    ret

.size lower_bound, .-lower_bound
