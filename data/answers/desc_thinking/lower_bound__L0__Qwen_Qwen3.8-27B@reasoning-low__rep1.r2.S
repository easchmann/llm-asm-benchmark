    .text
    .globl lower_bound

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12              # r12 = n
    movq %rsi, %r13              # r13 = sorted
    movq %rdx, %r14              # r14 = q
    movq %rcx, %r15              # r15 = keys
    movq %r8,  %rbx              # rbx = idx

    xorq %rdi, %rdi              # t = 0

.Louter:
    cmpq %r14, %rdi              # t >= q?
    jge  .Ldone

    xorq %r10, %r10              # lo = 0
    movq %r12, %r11              # hi = n
    movq (%r15, %rdi, 8), %rsi  # key = keys[t]

.Linner:
    cmpq %r11, %r10              # lo >= hi?
    jge  .Lstore

    # mid = lo + (hi - lo) / 2
    movq %r11, %rax              # rax = hi
    subq %r10, %rax              # rax = hi - lo
    shrq $1, %rax                # rax = (hi - lo) / 2
    addq %r10, %rax              # rax = mid

    # if sorted[mid] < key then lo = mid+1 else hi = mid
    movq (%r13, %rax, 8), %r8   # r8 = sorted[mid]
    cmpq %rsi, %r8              # flags from sorted[mid] - key
    setl %al                    # al = 1 if sorted[mid] < key
    jz   .Lgo_left             # if al == 0, sorted[mid] >= key

    # sorted[mid] < key: lo = mid + 1
    leaq 1(%rax), %r10
    jmp  .Linner

.Lgo_left:
    # sorted[mid] >= key: hi = mid
    movq %rax, %r11
    jmp  .Linner

.Lstore:
    movq %r10, (%rbx, %rdi, 8)  # idx[t] = lo
    incq %rdi
    jmp  .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
