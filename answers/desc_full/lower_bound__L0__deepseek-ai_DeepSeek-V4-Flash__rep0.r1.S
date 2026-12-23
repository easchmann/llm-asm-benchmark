    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    xor     %r9, %r9              # t = 0
    test    %rdx, %rdx
    jle     .Ldone                 # if q <= 0, return

.Lloop_t:
    movq    (%rcx,%r9,8), %r10    # r10 = keys[t]
    xor     %r11, %r11            # lo = 0
    movq    %rdi, %r12            # hi = n   (uses r12, but we'll push/pop)

    # Since we must preserve r12, we'll push it on stack and pop at end.
    push    %r12
    movq    %rdi, %r12            # hi = n

.Lbinary_search:
    cmp     %r12, %r11             # while (lo < hi)
    jge     .Lstore

    movq    %r12, %rax
    subq    %r11, %rax            # rax = hi - lo
    shrq    %rax                  # rax = (hi - lo) / 2
    addq    %r11, %rax            # rax = mid = lo + (hi-lo)/2

    leaq    (%rsi,%rax,8), %r13   # r13 = &sorted[mid] (callee-saved, but we push/pop)
    push    %r13
    movq    (%r13), %r14          # r14 = sorted[mid] (callee-saved, push/pop)
    push    %r14
    cmp     %r10, %r14            # if sorted[mid] < keys[t]
    pop     %r14
    pop     %r13
    jge     .Lelse

    leaq    1(%rax), %r11         # lo = mid + 1
    jmp     .Lbinary_search

.Lelse:
    movq    %rax, %r12            # hi = mid
    jmp     .Lbinary_search

.Lstore:
    movq    %r11, (%r8,%r9,8)     # idx[t] = lo
    pop     %r12                  # restore r12
    incq    %r9                   # t++
    cmp     %rdx, %r9
    jl      .Lloop_t

.Ldone:
    ret
    .size lower_bound, .-lower_bound
