.text
.globl lower_bound
lower_bound:
    pushq %r12
    pushq %r13
    pushq %r14
    movq %rdi, %r14          # r14 = n
    xorq %r9, %r9            # t = 0

.Louter:
    cmpq %rdx, %r9
    jge .Ldone

    movq (%rcx,%r9,8), %r10  # key = keys[t]
    xorq %r11, %r11          # lo = 0
    movq %r14, %r12          # hi = n

.Linner:
    cmpq %r12, %r11          # lo - hi
    jge .Lstore

    movq %r12, %r13
    subq %r11, %r13          # hi - lo
    shrq %r13                # (hi - lo) / 2
    addq %r11, %r13          # mid = lo + (hi - lo)/2

    movq (%rsi,%r13,8), %rax # sorted[mid]
    cmpq %r10, %rax
    jge .Lhi                 # if sorted[mid] >= key, hi = mid
    leaq 1(%r13), %r11       # else lo = mid + 1
    jmp .Linner

.Lhi:
    movq %r13, %r12
    jmp .Linner

.Lstore:
    movq %r11, (%r8,%r9,8)   # idx[t] = lo
    incq %r9
    jmp .Louter

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    ret
