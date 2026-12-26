.globl spmv
.text
spmv:
    # System V arguments:
    #   %rdi = nrows
    #   %rsi = ncols   (not needed after setup)
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   y is on the stack (first stack argument)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12

    # Stack layout now (relative to %rsp):
    #   0(%rsp)  = saved %r12
    #   8(%rsp)  = saved %rbx
    #   16(%rsp) = saved %rbp
    #   24(%rsp) = return address
    #   32(%rsp) = y  (7th argument)
    movq 32(%rsp), %r10         # r10 = y

    movq %rcx, %rbx             # rbx = col  (callee-saved, keeps col for rows)
    xorq %r11, %r11             # r11 = i = 0

row_loop:
    cmpq %rdi, %r11
    jge done

    movq (%rdx, %r11, 8),  %rax       # rax = k = rowptr[i]
    movq 8(%rdx, %r11, 8), %r12       # r12 = rowptr[i+1]

    vxorpd %xmm0, %xmm0, %xmm0        # acc = 0.0

inner_loop:
    cmpq %r12, %rax
    jge row_done

    movq (%rbx, %rax, 8), %rsi        # rsi = col[k]
    vmovsd (%r8, %rax, 8), %xmm1      # xmm1 = val[k]
    vmulsd (%r9, %rsi, 8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0        # acc += xmm1
    incq %rax
    jmp inner_loop

row_done:
    vmovsd %xmm0, (%r10, %r11, 8)     # y[i] = acc
    incq %r11
    jmp row_loop

done:
    vzeroupper
    popq %r12
    popq %rbx
    popq %rbp
    ret
