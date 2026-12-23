.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12        # r12 = sorted
    movq %rdi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = q
    movq %rcx, %r15        # r15 = keys
    movq %r8, %rbp         # rbp = idx

    xorl %ebx, %ebx        # rbx = t

.Louter:
    cmpq %r14, %rbx
    jge .Lepilogue

    movq (%r15, %rbx, 8), %rax   # rax = key

    # binary search: find min i in [0,n] with sorted[i] >= key
    xorl %r10d, %r10d      # lo = 0
    movq %r13, %r9         # hi = n

.Lbin:
    cmpq %r9, %r10
    jge .Lstore            # lo >= hi -> done

    movq %r10, %r11
    addq %r9, %r11
    shrq $1, %r11          # mid = (lo + hi) / 2

    movq (%r12, %r11, 8), %r8   # r8 = sorted[mid]
    cmpq %rax, %r8
    jge .Lge               # sorted[mid] >= key -> hi = mid
    # sorted[mid] < key -> lo = mid + 1
    leaq 1(%r11), %r10
    jmp .Lbin
.Lge:
    movq %r11, %r9
    jmp .Lbin

.Lstore:
    movq %r10, (%rbp, %rbx, 8)
    incq %rbx
    jmp .Louter

.Lepilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
