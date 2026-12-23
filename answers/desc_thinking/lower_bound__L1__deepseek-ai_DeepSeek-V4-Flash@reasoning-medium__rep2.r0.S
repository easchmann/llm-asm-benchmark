/* lower_bound implementation for x86-64, AT&T syntax */
.text
.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12         # r12 = n
    movq %rsi, %r13         # r13 = sorted
    movq %rdx, %r14         # r14 = q
    movq %rcx, %r15         # r15 = keys
    movq %r8, %rbx          # rbx = idx

    xorl %ebp, %ebp         # t = 0

.Lloop:
    cmpq %r14, %rbp         # t < q ?
    jge .Lend

    movq (%r15,%rbp,8), %rdi   # rdi = key

    # binary search: low = rsi, high = rdx
    xorl %esi, %esi         # low = 0
    movq %r12, %rdx         # high = n

.Lbin:
    cmpq %rdx, %rsi         # low < high ?
    jge .Lfound

    # mid = low + (high - low) / 2
    movq %rdx, %rax
    subq %rsi, %rax
    shrq %rax
    addq %rsi, %rax

    movq (%r13,%rax,8), %rcx    # rcx = sorted[mid]
    cmpq %rdi, %rcx             # sorted[mid] >= key ?
    jge .Lge

    # low = mid + 1
    leaq 1(%rax), %rsi
    jmp .Lbin

.Lge:
    # high = mid
    movq %rax, %rdx
    jmp .Lbin

.Lfound:
    movq %rsi, (%rbx,%rbp,8)    # idx[t] = low
    incq %rbp
    jmp .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
