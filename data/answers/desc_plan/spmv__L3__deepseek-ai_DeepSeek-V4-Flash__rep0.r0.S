.globl spmv

spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load y pointer from stack (after 5 pushes)
    movq 48(%rsp), %r13        # y

    movq %r9, %rbx             # x
    movq %rdx, %r14            # rowptr
    movq %rcx, %r15            # col

    xorq %r10, %r10            # row index = 0

.Louter_check:
    cmpq %rdi, %r10            # if row >= nrows, done
    jae .Ldone

    # Load start = rowptr[row], end = rowptr[row+1]
    movq (%r14,%r10,8), %r11   # start
    movq 8(%r14,%r10,8), %rax  # end

    cmpq %rax, %r11
    je .Lempty_row

    # Inner loop setup
    movq %r11, %r12
    imulq $8, %r12
    addq %r15, %r12            # colptr = col + start*8

    leaq (%r8,%r11,8), %rax    # valptr = val + start*8
    movq %rax, %rcx            # use rcx as valptr

    subq %r11, %r9             # free r9 for count? no—we use rsi for count
    movq %rax, %rsi            # temp count register
    subq %r11, %rsi            # we'll fix below

    movq (%r14,%r10,8), %r11   # reload start
    movq 8(%r14,%r10,8), %rax  # reload end
    subq %r11, %rax            # count = end - start
    movq %rax, %rsi            # rsi = count

    xorpd %xmm0, %xmm0         # acc = 0.0

.Linner_loop:
    testq %rsi, %rsi
    jle .Linner_done

    movq (%r12), %rdx          # column index j
    movsd (%rcx), %xmm2        # val[k]
    movsd (%rbx,%rdx,8), %xmm1 # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %r12              # colptr++
    addq $8, %rcx              # valptr++
    decq %rsi
    jmp .Linner_loop

.Linner_done:
    movsd %xmm0, (%r13,%r10,8) # y[row] = acc
    jmp .Lnext_row

.Lempty_row:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r13,%r10,8)

.Lnext_row:
    incq %r10
    jmp .Louter_check

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
