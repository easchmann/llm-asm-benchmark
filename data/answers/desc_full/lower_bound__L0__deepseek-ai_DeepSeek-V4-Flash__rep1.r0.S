.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Arguments:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    testq   %rdx, %rdx
    jle     .done               # If q <= 0, return

    xorl    %r9d, %r9d          # t = 0 (index into keys/idx)

.Lloop_t:
    cmpq    %rdx, %r9           # while (t < q)
    jge     .done

    movq    (%rcx,%r9,8), %r10  # key = keys[t]

    xorl    %eax, %eax          # lo = 0
    movq    %rdi, %r11          # hi = n

.Lbinsearch:
    cmpq    %r11, %rax          # while (lo < hi)
    jge     .write_idx

    movq    %rax, %r12
    addq    %r11, %r12
    shrq    %r12                # mid = lo + (hi - lo) / 2   (shr = division by 2)

    movq    (%rsi,%r12,8), %r13 # sorted[mid]
    cmpq    %r10, %r13
    jge     .set_hi

    # sorted[mid] < key
    leaq    1(%r12), %rax       # lo = mid + 1
    jmp     .Lbinsearch

.set_hi:
    movq    %r12, %r11          # hi = mid
    jmp     .Lbinsearch

.write_idx:
    movq    %rax, (%r8,%r9,8)   # idx[t] = lo
    incq    %r9
    jmp     .Lloop_t

.done:
    ret
