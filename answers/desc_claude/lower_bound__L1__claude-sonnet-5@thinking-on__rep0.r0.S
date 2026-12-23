    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Register usage (all caller-saved, no need to save/restore anything):
#   rdi (in) n            -> copied to r9
#   rsi (in) sorted       -> copied to r10
#   rdx (in) q            -> copied to r11 (used as outer loop counter)
#   rcx (in) keys         -> advanced as pointer
#   r8  (in) idx          -> advanced as pointer
#
#   Inner loop state:
#     rax = lo
#     rdx = hi
#     rsi = key for current query
#     rdi = mid (scratch)
lower_bound:
    movq    %rdi, %r9        # n
    movq    %rsi, %r10       # sorted
    movq    %rdx, %r11       # q (outer loop counter)

.Louter:
    movq    (%rcx), %rsi     # key = *keys
    xorq    %rax, %rax       # lo = 0
    movq    %r9, %rdx        # hi = n

.Linner:
    cmpq    %rdx, %rax
    jge     .Lstore          # if lo >= hi, binary search done

    movq    %rdx, %rdi
    subq    %rax, %rdi       # rdi = hi - lo
    shrq    $1, %rdi         # rdi = (hi - lo) / 2
    addq    %rax, %rdi       # rdi = mid = lo + (hi-lo)/2

    cmpq    %rsi, (%r10,%rdi,8)   # sorted[mid] - key
    jge     .Lhi                  # if sorted[mid] >= key, hi = mid

    leaq    1(%rdi), %rax         # else lo = mid + 1
    jmp     .Linner

.Lhi:
    movq    %rdi, %rdx            # hi = mid
    jmp     .Linner

.Lstore:
    movq    %rax, (%r8)          # idx[t] = lo
    addq    $8, %rcx             # keys++
    addq    $8, %r8              # idx++
    decq    %r11                 # q--
    jnz     .Louter

    ret

    .size lower_bound, .-lower_bound
