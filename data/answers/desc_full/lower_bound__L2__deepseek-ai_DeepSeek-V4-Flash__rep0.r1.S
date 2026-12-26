    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Input:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    #
    # For each key, find lower bound.
    # Scalar binary search per key.

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = sorted
    movq %rdx, %r13          # r13 = q
    movq %rcx, %r14          # r14 = keys
    movq %r8,  %r15          # r15 = idx

    xorq %rbp, %rbp          # t = 0
.Lkey_loop:
    cmpq %r13, %rbp
    jge .Ldone

    movq (%r14,%rbp,8), %rax # rax = keys[t]

    # Binary search in sorted[0..n-1]
    xorl %ecx, %ecx          # lo = 0
    movq %rbx, %rdx          # hi = n

.Lsearch:
    cmpq %rdx, %rcx
    jge .Lfound

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rsi
    subq %rcx, %rsi
    shrq %rsi
    addq %rcx, %rsi          # rsi = mid

    movq (%r12,%rsi,8), %rdi # rdi = sorted[mid]
    cmpq %rax, %rdi
    jge .Lgo_left

    # sorted[mid] < key -> lo = mid + 1
    leaq 1(%rsi), %rcx
    jmp .Lsearch

.Lgo_left:
    movq %rsi, %rdx          # hi = mid
    jmp .Lsearch

.Lfound:
    movq %rcx, (%r15,%rbp,8) # idx[t] = lo
    incq %rbp
    jmp .Lkey_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
