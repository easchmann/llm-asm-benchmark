    .text
    .globl lower_bound

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r11              # r11 = n
    mov %rsi, %r13              # r13 = sorted
    mov %rdx, %r12              # r12 = q
    mov %rcx, %r14              # r14 = keys
    mov %r8,  %r15              # r15 = idx

    xor %r10, %r10              # r10 = t = 0

.Louter:
    cmp %r12, %r10
    jge .Ldone

    movq $0, %rax               # lo = 0
    movq %r11, %rcx             # hi = n
    movq (%r14, %r10, 8), %rdx  # key = keys[t]

.Linner:
    cmpq %rax, %rcx             # lo < hi?
    jge .Lstore

    # mid = lo + (hi - lo) / 2
    movq %rcx, %rbx             # rbx = hi
    subq %rax, %rbx             # rbx = hi - lo
    shrq $1, %rbx               # rbx = (hi - lo) / 2
    addq %rax, %rbx             # rbx = mid

    # if sorted[mid] < key then lo = mid+1, else hi = mid
    cmpq %rdx, (%r13, %rbx, 8)  # sorted[mid] - key
    jge .Lgo_left               # sorted[mid] >= key → hi = mid

    # sorted[mid] < key → lo = mid + 1
    addq $1, %rbx
    movq %rbx, %rax
    jmp .Linner

.Lgo_left:
    movq %rbx, %rcx             # hi = mid
    jmp .Linner

.Lstore:
    movq %rax, (%r15, %r10, 8)  # idx[t] = lo
    incq %r10
    jmp .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
