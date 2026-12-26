.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    xorl %r9d, %r9d          # t = 0
.Lloop:
    cmpq %rdx, %r9           # while (t < q)
    jge .Ldone

    movq (%rcx,%r9,8), %r10  # key = keys[t]

    # binary search on [0, n)
    xorl %eax, %eax          # lo = 0
    movq %rdi, %r11          # hi = n

.Lbinsearch:
    cmpq %r11, %rax          # while (lo < hi)
    jge .Lfound

    movq %rax, %r12
    addq %r11, %r12
    shrq %r12               # mid = (lo + hi) / 2

    movq (%rsi,%r12,8), %r13 # sorted[mid]
    cmpq %r10, %r13
    jl .Lmove_lo             # if sorted[mid] < key, lo = mid+1
    movq %r12, %r11          # else hi = mid
    jmp .Lbinsearch

.Lmove_lo:
    leaq 1(%r12), %rax
    jmp .Lbinsearch

.Lfound:
    movq %rax, (%r8,%r9,8)   # idx[t] = lo
    incq %r9
    jmp .Lloop

.Ldone:
    popq %rbp
    ret
