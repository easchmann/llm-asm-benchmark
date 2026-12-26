.globl lower_bound
.text

lower_bound:
    # System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    testq %rdx, %rdx
    jle .Ldone
    xorl %r9d, %r9d          # i = 0 (key index)
    
.Louter:
    movq (%rcx,%r9,8), %r10  # key = keys[i]
    movq %rdi, %r11          # lo = n
    xorl %r12d, %r12d        # hi = 0? Actually we use lo=n, mid
    # Actually we set lo = 0, hi = n
    xorl %eax, %eax          # lo = 0
    movq %rdi, %r12          # hi = n

.Lbinsearch:
    cmpq %rax, %r12
    jle .Lfound_lo           # if lo >= hi, done
    leaq (%rax,%r12), %r13
    shrq %r13                # mid = (lo+hi)/2
    movq (%rsi,%r13,8), %r14 # sorted[mid]
    cmpq %r14, %r10
    jle .Lset_hi             # if key <= sorted[mid], hi = mid
    leaq 1(%r13), %rax       # else lo = mid+1
    jmp .Lbinsearch

.Lset_hi:
    movq %r13, %r12          # hi = mid
    jmp .Lbinsearch

.Lfound_lo:
    movq %rax, (%r8,%r9,8)   # idx[i] = lo
    incq %r9
    cmpq %rdx, %r9
    jl .Louter
.Ldone:
    ret
