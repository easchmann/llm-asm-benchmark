.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee‑saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in registers that will survive the loops
    movq   %rdi, %r12          # r12 = n
    movsd  %xmm0, %xmm2        # xmm2 = alpha
    movsd  %xmm1, %xmm3        # xmm3 = beta

    # Set up row pointers
    movq   %rsi, %rbp          # rbp = A (current row start)
    movq   %rdx, %r13          # r13 = B (current row start)
    movq   %rcx, %r14          # r14 = tmp (current element)
    movq   %r9,  %r15          # r15 = y   (current element)

    # i = 0
    xorl   %ebx, %ebx

.Lrow_loop:
    cmpq   %r12, %rbx          # i < n ?
    jge    .Lend

    # Inner loop over columns j = 0 .. n-1
    xorl   %ecx, %ecx          # j = 0
    movq   %r8, %rdi           # x pointer (start of x array)

    xorpd  %xmm4, %xmm4        # sumA = 0.0
    xorpd  %xmm5, %xmm5        # sumB = 0.0

.Lcol_loop:
    cmpq   %r12, %rcx          # j < n ?
    jge    .Lcol_done

    # Load A[i][j], B[i][j], x[j]
    movsd  (%rbp,%rcx,8), %xmm6
    movsd  (%r13,%rcx,8), %xmm7
    movsd  (%rdi,%rcx,8), %xmm1

    # sumA += A[i][j] * x[j]
    mulsd  %xmm1, %xmm6
    addsd  %xmm6, %xmm4

    # sumB += B[i][j] * x[j]
    mulsd  %xmm7, %xmm1
    addsd  %xmm1, %xmm5

    incq   %rcx
    jmp    .Lcol_loop

.Lcol_done:
    # tmp[i] = sumA
    movsd  %xmm4, (%r14)

    # y[i] = alpha * sumA + beta * sumB
    movsd  %xmm2, %xmm6        # xmm6 = alpha
    mulsd  %xmm4, %xmm6        # xmm6 = alpha * sumA
    movsd  %xmm3, %xmm7        # xmm7 = beta
    mulsd  %xmm5, %xmm7        # xmm7 = beta * sumB
    addsd  %xmm6, %xmm7        # xmm7 = alpha*sumA + beta*sumB
    movsd  %xmm7, (%r15)

    # Advance to the next row
    movq   %r12, %r10
    shlq   $3, %r10            # r10 = n * 8  (row stride in bytes)
    addq   %r10, %rbp          # A += n*8
    addq   %r10, %r13          # B += n*8
    addq   $8, %r14            # tmp++
    addq   $8, %r15            # y++
    incq   %rbx                # i++

    jmp    .Lrow_loop

.Lend:
    # Restore callee‑saved registers
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
.size gesummv, .-gesummv
