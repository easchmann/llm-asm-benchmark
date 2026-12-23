.globl lower_bound
.text

lower_bound:
    # System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    testq %rdx, %rdx
    jle .Ldone
    xorl %r9d, %r9d          # i = 0 (key index)

.Louter:
    movq (%rcx,%r9,8), %r10  # key = keys[i]
    xorl %eax, %eax          # lo = 0
    movq %rdi, %r11          # hi = n

.Lbinsearch:
    cmpq %rax, %r11
    jle .Lfound_lo
    leaq (%rax,%r11), %r12   # use r12 as temp mid (caller-saved)
    shrq %r12
    movq (%rsi,%r12,8), %r13 # sorted[mid] (caller-saved)
    cmpq %r13, %r10
    jle .Lset_hi
    leaq 1(%r12), %rax       # lo = mid+1
    jmp .Lbinsearch

.Lset_hi:
    movq %r12, %r11          # hi = mid
    jmp .Lbinsearch

.Lfound_lo:
    movq %rax, (%r8,%r9,8)   # idx[i] = lo
    incq %r9
    cmpq %rdx, %r9
    jl .Louter

.Ldone:
    ret
