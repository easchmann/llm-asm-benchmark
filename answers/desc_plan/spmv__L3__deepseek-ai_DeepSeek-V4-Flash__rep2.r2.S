.section .text
.globl spmv
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # After pushing 4 regs: rsp = original - 32
    # Original stack arg (y) is at original rsp+8 = (rsp+32)+8 = rsp+40
    movq 40(%rsp), %rbx        # y pointer
    xorl %eax, %eax            # row index = 0

.Lrow_loop:
    cmpq %rdi, %rax
    jge .Ldone

    movq (%rdx,%rax,8), %r13   # start = rowptr[i]
    movq 8(%rdx,%rax,8), %r14  # end   = rowptr[i+1]

    cmpq %r13, %r14
    jne .Lprocess_row

    # Empty row: y[i] = 0.0
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Lprocess_row:
    vxorpd %xmm0, %xmm0, %xmm0
    movq %r13, %r11            # k = start

.Lscalar_loop:
    cmpq %r14, %r11
    jge .Lscalar_done

    movsd (%r8,%r11,8), %xmm1  # val[k]
    movq (%rcx,%r11,8), %rsi   # col[k]
    movsd (%r9,%rsi,8), %xmm2  # x[col[k]]
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    movsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lrow_loop

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
