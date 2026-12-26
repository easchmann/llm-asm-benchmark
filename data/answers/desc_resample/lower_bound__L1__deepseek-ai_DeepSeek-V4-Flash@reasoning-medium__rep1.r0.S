.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8, %rbx           # idx

    xorl %edi, %edi          # t = 0
    jmp .Lloop_cond

.Lloop_body:
    movq (%r15,%rdi,8), %rsi # key = keys[t]

    # binary search on sorted[0..n-1] for lower_bound(key)
    xorl %edx, %edx          # lo = 0
    movq %r12, %r8           # hi = n

.Lbin_cond:
    cmpq %r8, %rdx
    jge .Lbin_done

    # mid = lo + (hi - lo) / 2
    movq %r8, %rax
    subq %rdx, %rax
    shrq $1, %rax
    addq %rdx, %rax          # rax = mid

    movq (%r13,%rax,8), %rcx # sorted[mid]
    cmpq %rcx, %rsi          # key - sorted[mid]
    jle .Lbin_hi             # if key <= sorted[mid], hi = mid

    # lo = mid + 1
    leaq 1(%rax), %rdx
    jmp .Lbin_cond

.Lbin_hi:
    movq %rax, %r8
    jmp .Lbin_cond

.Lbin_done:
    movq %rdx, (%rbx,%rdi,8) # idx[t] = lo
    incq %rdi                # t++

.Lloop_cond:
    cmpq %r14, %rdi          # t < q ?
    jl .Lloop_body

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
