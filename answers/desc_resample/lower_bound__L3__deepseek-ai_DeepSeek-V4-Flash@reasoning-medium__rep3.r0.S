.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12    # n
    movq %rsi, %r13    # sorted
    movq %rdx, %r14    # q
    movq %rcx, %r15    # keys
    movq %r8, %rbx     # idx

    xorq %r9, %r9      # i = 0
.Lloop:
    cmpq %r14, %r9
    jge .Lend

    movq (%r15,%r9,8), %r11  # key = keys[i]

    xorq %r8, %r8         # low = 0
    movq %r12, %rdx        # high = n

.Lwhile:
    cmpq %r8, %rdx
    jle .Ldone_search      # if low >= high, exit

    leaq (%r8,%rdx), %rax
    shrq $1, %rax          # mid = (low+high)/2

    movq (%r13,%rax,8), %rcx  # val = sorted[mid]
    cmpq %r11, %rcx
    jl .Llow_update        # if val < key, low = mid+1

    movq %rax, %rdx        # high = mid
    jmp .Lwhile

.Llow_update:
    leaq 1(%rax), %r8      # low = mid+1
    jmp .Lwhile

.Ldone_search:
    movq %r8, (%rbx,%r9,8) # idx[i] = low
    incq %r9
    jmp .Lloop

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size lower_bound, .-lower_bound
