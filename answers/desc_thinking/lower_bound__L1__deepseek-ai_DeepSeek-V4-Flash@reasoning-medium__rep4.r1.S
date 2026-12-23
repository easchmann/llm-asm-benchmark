    .text
    .globl lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %r12
    pushq %r13
    xorq %rax, %rax           # t = 0
.Lquery_loop:
    cmpq %rdx, %rax
    jge .Ldone                # if t >= q, exit

    movq (%rcx,%rax,8), %r9   # key = keys[t]

    # binary search: lo in r10, hi in r11
    xorl %r10d, %r10d         # lo = 0
    movq %rdi, %r11           # hi = n

.Lbin_loop:
    cmpq %r10, %r11
    jle .Lbin_done            # if lo >= hi, done

    # mid = lo + (hi - lo) / 2  (avoid overflow)
    movq %r11, %r12
    subq %r10, %r12           # r12 = hi - lo
    shrq %r12                 # r12 = (hi - lo) >> 1
    addq %r10, %r12           # r12 = mid

    movq (%rsi,%r12,8), %r13  # sorted[mid]
    cmpq %r9, %r13
    jge .Lge                  # if sorted[mid] >= key, go left
    # sorted[mid] < key: lo = mid + 1
    leaq 1(%r12), %r10
    jmp .Lbin_loop
.Lge:
    movq %r12, %r11           # hi = mid
    jmp .Lbin_loop

.Lbin_done:
    movq %r10, (%r8,%rax,8)   # idx[t] = lo
    incq %rax                 # t++
    jmp .Lquery_loop

.Ldone:
    popq %r13
    popq %r12
    ret
    .size lower_bound, .-lower_bound
