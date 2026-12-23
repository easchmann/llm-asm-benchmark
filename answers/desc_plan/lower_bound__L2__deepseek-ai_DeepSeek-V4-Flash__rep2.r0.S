.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack to 16 bytes (48+8=56, 56 mod 16 = 8? Actually 5*8=40; 40+8=48, 48 mod 16=0)

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq $0, %rbx              # t = 0 (key index)

.Louter_loop:
    cmpq %rdx, %rbx            # t >= q?
    jge .Ldone

    # Load key = keys[t]
    movq (%rcx,%rbx,8), %r14   # r14 = key

    # Initialize binary search bounds
    xorl %r12d, %r12d          # low = 0
    movq %rdi, %r13            # high = n

.Linner_loop:
    cmpq %r13, %r12            # low >= high?
    jge .Lstore_result

    # mid = (low + high) / 2 (unsigned)
    movq %r12, %r11
    addq %r13, %r11
    shrq $1, %r11              # r11 = mid

    # Load sorted[mid]
    movq (%rsi,%r11,8), %r15   # r15 = sorted[mid]

    # Compare sorted[mid] with key
    cmpq %r14, %r15
    jl .Lset_low               # if sorted[mid] < key, low = mid+1

    # else: high = mid
    movq %r11, %r13
    jmp .Linner_loop

.Lset_low:
    leaq 1(%r11), %r12         # low = mid + 1
    jmp .Linner_loop

.Lstore_result:
    # idx[t] = low
    movq %r12, (%r8,%rbx,8)

    # increment t
    incq %rbx
    jmp .Louter_loop

.Ldone:
    # restore callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
