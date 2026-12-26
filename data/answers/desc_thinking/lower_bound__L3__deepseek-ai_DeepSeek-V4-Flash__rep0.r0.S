.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone             # if q <= 0, do nothing

    xorl    %r9d, %r9d         # i = 0 (key index)

.Lloop_keys:
    movq    (%rcx,%r9,8), %r10 # load keys[i]
    xorl    %r11d, %r11d      # lo = 0
    movq    %rdi, %r12        # hi = n
    movq    %rdi, %r13        # ans = n (default if not found)

.Lbinary_search:
    cmpq    %r11, %r12
    jle     .Lstore           # if lo >= hi, done

    movq    %r11, %rax
    addq    %r12, %rax
    shrq    $1, %rax          # mid = (lo + hi) / 2

    movq    (%rsi,%rax,8), %r14  # sorted[mid]
    cmpq    %r14, %r10
    jle     .Lfound_lower     # if keys[i] <= sorted[mid], go left

    leaq    1(%rax), %r11     # else lo = mid + 1
    jmp     .Lbinary_search

.Lfound_lower:
    movq    %rax, %r13        # ans = mid
    movq    %rax, %r12        # hi = mid
    jmp     .Lbinary_search

.Lstore:
    movq    %r13, (%r8,%r9,8) # idx[i] = ans
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_keys

.Ldone:
    ret
