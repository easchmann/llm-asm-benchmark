.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r15        # n
    movq %rsi, %r14        # sorted
    movq %rdx, %r13        # q
    movq %rcx, %r12        # keys
    movq %r8, %rbx         # idx

    xorl %r10d, %r10d      # t = 0

.Lloop_t:
    # if (t >= q) break
    cmpq %r13, %r10
    jge .Ldone

    # key = keys[t]
    movq (%r12,%r10,8), %rax

    # binary search initialization
    xorl %esi, %esi        # lo = 0
    movq %r15, %rdi        # hi = n

.Lbinary_loop:
    # while (lo < hi)
    cmpq %rdi, %rsi
    jge .Lbinary_end

    # mid = lo + (hi - lo) / 2
    movq %rdi, %rcx        # rcx = hi
    subq %rsi, %rcx        # rcx = hi - lo
    shrq $1, %rcx          # rcx = (hi - lo) / 2
    addq %rsi, %rcx        # rcx = mid

    # if (sorted[mid] >= key) go to else
    movq (%r14,%rcx,8), %rdx   # rdx = sorted[mid]
    cmpq %rax, %rdx
    jge .Lelse

    # sorted[mid] < key → lo = mid + 1
    leaq 1(%rcx), %rsi
    jmp .Lbinary_loop

.Lelse:
    # sorted[mid] >= key → hi = mid
    movq %rcx, %rdi
    jmp .Lbinary_loop

.Lbinary_end:
    # idx[t] = lo
    movq %rsi, (%rbx,%r10,8)

    incq %r10               # t++
    jmp .Lloop_t

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
