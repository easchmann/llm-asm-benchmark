.globl lower_bound
lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into safe registers
    movq %rdi, %r15          # r15 = n
    movq %rsi, %r12          # r12 = sorted
    movq %rdx, %rbx          # rbx = q
    movq %rcx, %r14          # r14 = keys
    movq %r8,  %r13          # r13 = idx

    xorq %rbp, %rbp          # t = 0

.Louter:
    cmpq %rbx, %rbp
    jge .Ldone

    # load key = keys[t]
    movq (%r14,%rbp,8), %r9

    # binary search init
    xorq %rax, %rax          # lo = 0
    movq %r15, %rcx          # hi = n

.Linner:
    cmpq %rcx, %rax
    jge .Linner_done

    # mid = lo + (hi - lo) / 2
    movq %rcx, %rdx
    subq %rax, %rdx
    shrq $1, %rdx
    addq %rax, %rdx

    # if sorted[mid] < key
    movq (%r12,%rdx,8), %r10
    cmpq %r9, %r10
    jge .Lelse
    leaq 1(%rdx), %rax       # lo = mid + 1
    jmp .Linner

.Lelse:
    movq %rdx, %rcx          # hi = mid
    jmp .Linner

.Linner_done:
    # idx[t] = lo
    movq %rax, (%r13,%rbp,8)

    incq %rbp
    jmp .Louter

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
