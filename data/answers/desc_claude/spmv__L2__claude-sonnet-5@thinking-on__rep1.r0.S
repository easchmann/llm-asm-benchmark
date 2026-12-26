.text
.globl spmv
.type spmv, @function

spmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Load y pointer: 7th integer argument, passed on stack.
    # At function entry (before pushes) it was at 8(%rsp).
    # We pushed 6 registers (48 bytes), so now it is at 56(%rsp).
    mov 56(%rsp), %r10         # r10 = y

    mov %rdi, %rbx              # rbx = nrows
    mov %rdx, %r12              # r12 = rowptr
    mov %rcx, %r13              # r13 = col
    mov %r8,  %r14              # r14 = val
    mov %r9,  %r15              # r15 = x

    xor %r11, %r11               # r11 = i = 0

    test %rbx, %rbx
    jle .Ldone

.Lrowloop:
    mov (%r12,%r11,8), %rax      # rax = rowptr[i]
    mov 8(%r12,%r11,8), %rdx     # rdx = rowptr[i+1]

    xorpd %xmm0, %xmm0           # sum = 0.0

    cmp %rax, %rdx
    jle .Lrowend

.Lnzloop:
    mov (%r13,%rax,8), %rcx      # rcx = col[j]
    movsd (%r14,%rax,8), %xmm1   # xmm1 = val[j]
    movsd (%r15,%rcx,8), %xmm2   # xmm2 = x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rax
    cmp %rax, %rdx
    jg .Lnzloop

.Lrowend:
    movsd %xmm0, (%r10,%r11,8)   # y[i] = sum

    inc %r11
    cmp %r11, %rbx
    jg .Lrowloop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size spmv, .-spmv
