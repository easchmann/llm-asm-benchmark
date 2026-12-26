.globl lower_bound
.type  lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = sorted
    movq    %rdx, %r12      # r12 = q (used as countdown)
    movq    %rcx, %r13      # r13 = keys
    movq    %r8,  %r14      # r14 = idx

    testq   %r12, %r12
    jle     .Ldone

    xorq    %rax, %rax      # j = 0

.Louter:
    movq    (%r13, %rax, 8), %r9   # r9 = keys[j]

    xorq    %rbx, %rbx              # lo = 0
    movq    %r10, %rcx              # hi = n

.Linner:
    cmpq    %rcx, %rbx              # lo >= hi?
    jge     .Lfound

    # mid = (lo + hi) / 2
    movq    %rbx, %r15
    addq    %rcx, %r15
    sarq    $1, %r15                # r15 = mid

    # Compare sorted[mid] with key
    movq    (%r11, %r15, 8), %r8
    cmpq    %r9, %r8                # sorted[mid] vs key
    jge     .Lgo_left               # sorted[mid] >= key -> hi = mid

    # lo = mid + 1
    incq    %r15
    movq    %r15, %rbx
    jmp     .Linner

.Lgo_left:
    # hi = mid
    movq    %r15, %rcx
    jmp     .Linner

.Lfound:
    # idx[j] = lo
    movq    %rbx, (%r14, %rax, 8)

    decq    %r12
    jle     .Ldone
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size lower_bound, .-lower_bound
