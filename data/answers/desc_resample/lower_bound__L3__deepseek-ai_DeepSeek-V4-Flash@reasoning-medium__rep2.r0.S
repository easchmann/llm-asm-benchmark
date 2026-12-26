.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted
    movq %rdx, %r14          # r14 = q
    movq %rcx, %r15          # r15 = keys
    movq %r8, %rbx           # rbx = idx

    xorl %r9d, %r9d          # i = 0
.Louter:
    cmpq %r9, %r14
    jle .Lend_outer          # if i >= q, exit

    movq (%r15,%r9,8), %rsi  # key = keys[i]

    xorl %r10d, %r10d        # low = 0
    movq %r12, %r11          # high = n
    jmp .Lcheck_loop

.Lbin_search_loop:
    movq %r11, %rax
    subq %r10, %rax
    shrq %rax
    addq %r10, %rax          # rax = mid
    movq %rax, %rdx          # rdx = mid

    movq (%r13,%rdx,8), %rax # rax = sorted[mid]
    cmpq %rsi, %rax
    jl  .Lkey_less           # if sorted[mid] < key

    movq %rdx, %r11          # high = mid
    jmp .Lcheck_loop

.Lkey_less:
    leaq 1(%rdx), %r10       # low = mid + 1

.Lcheck_loop:
    cmpq %r10, %r11
    jne .Lbin_search_loop    # while (low != high)

    movq %r10, (%rbx,%r9,8)  # idx[i] = low
    incq %r9
    jmp .Louter

.Lend_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
