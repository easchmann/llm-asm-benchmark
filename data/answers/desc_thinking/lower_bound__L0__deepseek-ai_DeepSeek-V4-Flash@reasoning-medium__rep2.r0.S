.text
.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %r14
    pushq %r15
    movq %rsi, %r14          # r14 = sorted
    movq %rcx, %r15          # r15 = keys
    testq %rdx, %rdx
    jz .Ldone
.Lloop:
    decq %rdx                # t = q-1, q-2, ..., 0
    movq (%r15,%rdx,8), %rbx # key = keys[t]
    xorl %r9d, %r9d          # lo = 0
    movq %rdi, %r10          # hi = n
.Lsearch:
    cmpq %r10, %r9
    jge .Lstore
    movq %r10, %r11          # mid = hi
    subq %r9, %r11           # mid = hi - lo
    shrq %r11                # mid = (hi - lo) / 2
    addq %r9, %r11           # mid = lo + (hi - lo) / 2
    movq (%r14,%r11,8), %rax # sorted[mid]
    cmpq %rbx, %rax
    jge .Lhi_mid
    leaq 1(%r11), %r9        # lo = mid + 1
    jmp .Lsearch
.Lhi_mid:
    movq %r11, %r10          # hi = mid
    jmp .Lsearch
.Lstore:
    movq %r9, (%r8,%rdx,8)   # idx[t] = lo
    testq %rdx, %rdx
    jnz .Lloop
.Ldone:
    popq %r15
    popq %r14
    popq %rbx
    ret
