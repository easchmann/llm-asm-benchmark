    .text
    .globl spmv
    .type spmv, @function

# System V x86-64 calling convention:
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# [rsp+8] = y  (7th argument, on stack)

spmv:
    # Save the stack pointer argument (y) before touching the stack
    movq 8(%rsp), %r11    # r11 = y (7th arg on stack)

    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save pointers to callee-saved registers
    movq %rdx, %r12   # r12 = rowptr
    movq %rcx, %r13   # r13 = col
    movq %r8, %r14    # r14 = val
    movq %r9, %r15    # r15 = x

    # %rdi = nrows
    # %r11 = y
    # %r12 = rowptr
    # %r13 = col
    # %r14 = val
    # %r15 = x

    xorl %ebx, %ebx      # i = 0

.Louter:
    cmpq %rdi, %rbx
    jge .Ldone

    # Get rowptr[i] and rowptr[i+1]
    movq (%r12,%rbx,8), %rcx   # rcx = rowptr[i]
    movq 8(%r12,%rbx,8), %r10  # r10 = rowptr[i+1]

    # s = 0.0
    xorpd %xmm0, %xmm0

    # k = rowptr[i]
    movq %rcx, %r9

.Linner:
    cmpq %r10, %r9
    jge .Lendinner

    # Get col[k]
    movq (%r13,%r9,8), %rax    # rax = col[k]

    # Load val[k] into xmm1
    movsd (%r14,%r9,8), %xmm1  # val[k]

    # Load x[col[k]] into xmm2
    movsd (%r15,%rax,8), %xmm2 # x[col[k]]

    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # k++
    incq %r9
    jmp .Linner

.Lendinner:
    # y[i] = s
    movsd %xmm0, (%r11,%rbx,8)

    # i++
    incq %rbx
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size spmv, .-spmv
