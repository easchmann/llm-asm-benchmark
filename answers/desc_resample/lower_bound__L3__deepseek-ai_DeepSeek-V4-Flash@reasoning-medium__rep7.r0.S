.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = sorted
    movq %rdx, %r14         # r14 = q
    movq %rcx, %r15         # r15 = keys
    movq %r8, %rbx          # rbx = idx

    xorl %ecx, %ecx         # i = 0
.Lloop_q:
    cmpq %r14, %rcx          # i < q ?
    jge .Ldone

    # key = keys[i]
    movq (%r15,%rcx,8), %rax # rax = key

    # binary search: lo = 0 (rdx), hi = n (rsi)
    xorl %edx, %edx          # lo = 0
    movq %r12, %rsi          # hi = n

.Lwhile:
    cmpq %rsi, %rdx          # lo < hi ?
    jge .Lend_search

    # mid = lo + (hi - lo) / 2
    movq %rsi, %rdi
    subq %rdx, %rdi          # rdi = hi - lo
    sarq $1, %rdi            # rdi = (hi - lo) / 2
    addq %rdx, %rdi          # rdi = mid

    # compare sorted[mid] with key
    movq (%r13,%rdi,8), %r8  # r8 = sorted[mid]
    cmpq %rax, %r8           # sorted[mid] < key ?
    jl .Lset_lo
    movq %rdi, %rsi          # hi = mid
    jmp .Lwhile
.Lset_lo:
    leaq 1(%rdi), %rdx       # lo = mid + 1
    jmp .Lwhile

.Lend_search:
    # idx[i] = lo (rdx)
    movq %rdx, (%rbx,%rcx,8)
    incq %rcx                # i++
    jmp .Lloop_q

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
