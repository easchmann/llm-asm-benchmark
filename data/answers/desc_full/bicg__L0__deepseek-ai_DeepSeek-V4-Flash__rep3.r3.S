.text
.globl bicg
bicg:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   8(%rsp) = r

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq  %rdi, %r15        # m
    movq  %rsi, %r14        # n
    movq  %rdx, %r13        # A
    movq  %rcx, %r12        # s
    movq  %r8, %rbx         # q
    movq  %r9, %r11         # p
    movq  16(%rbp), %r10    # r

    # Zero s[0..m-1]
    xorl  %eax, %eax
    xorpd %xmm0, %xmm0
.Lzero_s:
    cmpq  %r15, %rax
    jge   .Lzero_done
    movsd %xmm0, (%r12,%rax,8)
    incq  %rax
    jmp   .Lzero_s
.Lzero_done:

    # Main i loop
    xorl  %ecx, %ecx        # i = 0
.Li_loop:
    cmpq  %r14, %rcx
    jge   .Ldone

    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rcx,8)

    # Load r[i]
    movsd (%r10,%rcx,8), %xmm5

    # Row base = A + i*m
    movq  %r15, %rax        # m
    imulq %rcx, %rax
    leaq  (%r13,%rax,8), %rdi   # row_ptr = A + i*m*8

    # Inner j loop
    xorl  %esi, %esi        # j = 0
.Lj_loop:
    cmpq  %r15, %rsi
    jge   .Lnext_i

    # s[j] += r[i] * A[i,j]
    movsd (%rdi,%rsi,8), %xmm1    # A[i,j]
    movsd (%r12,%rsi,8), %xmm2    # s[j]
    movapd %xmm5, %xmm3
    mulsd %xmm1, %xmm3            # r[i]*A[i,j]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r12,%rsi,8)

    # q[i] += A[i,j] * p[j]
    movsd (%r11,%rsi,8), %xmm4    # p[j]
    mulsd %xmm1, %xmm4            # A[i,j]*p[j]
    addsd (%rbx,%rcx,8), %xmm4
    movsd %xmm4, (%rbx,%rcx,8)

    incq  %rsi
    jmp   .Lj_loop

.Lnext_i:
    incq  %rcx
    jmp   .Li_loop

.Ldone:
    # Restore callee-saved registers and return
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
