.globl lower_bound
.text

lower_bound:
    # System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # sorted
    movq %rdx, %r14          # q
    movq %rcx, %r15          # keys
    movq %r8, %rbx           # idx

    xorl %r8d, %r8d          # t = 0

.Lloop_t:
    cmpq %r14, %r8
    jge .Ldone

    movq (%r15,%r8,8), %r9   # key = keys[t]

    # Binary search in sorted[0..n-1]
    xorl %r10d, %r10d        # low = 0
    movq %r12, %r11          # high = n

.Lbinary:
    cmpq %r11, %r10
    jge .Lfound_low

    movq %r10, %rax
    addq %r11, %rax
    shrq $1, %rax            # mid = (low + high) / 2

    cmpq (%r13,%rax,8), %r9
    jle .Lgo_left            # if sorted[mid] >= key, search left

    leaq 1(%rax), %r10       # low = mid + 1
    jmp .Lbinary

.Lgo_left:
    movq %rax, %r11          # high = mid
    jmp .Lbinary

.Lfound_low:
    movq %r10, (%rbx,%r8,8)  # idx[t] = low
    incq %r8
    jmp .Lloop_t

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
