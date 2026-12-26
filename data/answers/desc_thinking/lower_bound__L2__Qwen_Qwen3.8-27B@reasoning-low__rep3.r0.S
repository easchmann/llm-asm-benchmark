    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    testq %rdx, %rdx
    jz    .Ldone

    xorq  %r12, %r12          # t = 0

.Louter:
    xorq  %r13, %r13          # lo = 0
    movq  %rdi, %r14          # hi = n
    movq  (%rcx, %r12, 8), %r15   # key = keys[t]

.Lbsearch:
    cmpq  %r14, %r13          # lo < hi?
    jge   .Lstore

    # mid = lo + ((hi - lo) >> 1)
    movq  %r14, %r11
    subq  %r13, %r11
    shrq  $1, %r11
    addq  %r13, %r11          # r11 = mid

    # if sorted[mid] >= key then hi = mid, else lo = mid + 1
    movq  (%rsi, %r11, 8), %rax
    cmpq  %r15, %rax
    jge   .Lgo_left
    leaq  1(%r11), %r13       # lo = mid + 1
    jmp   .Lbsearch
.Lgo_left:
    movq  %r11, %r14          # hi = mid
    jmp   .Lbsearch

.Lstore:
    movq  %r13, (%r8, %r12, 8)   # idx[t] = lo
    incq  %r12
    cmpq  %rdx, %r12
    jb    .Louter
    jmp   .Ldone

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size lower_bound, .-lower_bound
