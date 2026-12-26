.globl spmv
.text

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into registers we control
    movq %rdi, %r10          # r10 = nrows
    movq %rdx, %rbp          # rbp = rowptr
    movq %rcx, %r12          # r12 = col
    movq %r8, %r13           # r13 = val
    movq %r9, %r14           # r14 = x
    movq 56(%rsp), %r15      # r15 = y (7th argument, offset accounts for pushes + return address)

    xorq %rbx, %rbx          # i = 0

.Lrow_loop:
    cmpq %r10, %rbx          # if i >= nrows, done
    jge .Ldone

    # load start = rowptr[i], end = rowptr[i+1]
    movq (%rbp,%rbx,8), %r11
    movq 8(%rbp,%rbx,8), %r9

    cmpq %r11, %r9
    je .Lempty_row           # if start == end, y[i] = 0.0

    # initialize sum = 0.0
    xorpd %xmm0, %xmm0

    movq %r11, %rcx          # k = start

.Lnz_loop:
    cmpq %r9, %rcx
    jge .Lstore_row          # if k >= end, store sum

    # load val[k]
    movsd (%r13,%rcx,8), %xmm1
    # load col[k] into rax
    movq (%r12,%rcx,8), %rax
    # load x[col[k]]
    movsd (%r14,%rax,8), %xmm2
    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Lnz_loop

.Lstore_row:
    movsd %xmm0, (%r15,%rbx,8)   # y[i] = sum
    jmp .Lnext_row

.Lempty_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rbx,8)   # y[i] = 0.0

.Lnext_row:
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
