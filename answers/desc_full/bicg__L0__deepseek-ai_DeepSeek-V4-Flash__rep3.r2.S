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
    #   8(%rsp) = r   (after push, on stack)

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $24, %rsp

    # Save arguments
    movq  %rdi, -8(%rbp)    # m
    movq  %rsi, -16(%rbp)   # n
    movq  %rdx, -24(%rbp)   # A
    movq  %rcx, %r15        # s
    movq  %r8, %r14         # q
    movq  %r9, %r13         # p
    movq  16(%rbp), %r12    # r   (16(%rbp) because we pushed rbp and used rbp)

    # Zero s[0..m-1]
    xorl  %eax, %eax
    xorpd %xmm0, %xmm0
.Lzero_s:
    movsd %xmm0, (%r15,%rax,8)
    incq  %rax
    cmpq  -8(%rbp), %rax    # compare with m
    jl    .Lzero_s

    # Main i loop
    xorl  %r11d, %r11d      # i = 0
.Li_loop:
    cmpq  -16(%rbp), %r11   # i >= n?
    jge   .Ldone

    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r14,%r11,8)

    # Load r[i]
    movsd (%r12,%r11,8), %xmm5

    # Row base = A + i*m
    movq  -8(%rbp), %rax    # m
    imulq %r11, %rax
    leaq  (-24(%rbp), %rcx) # A pointer
    movq  %rcx, %rbx        # don't use, we'll use -24(%rbp)
    # Instead we do:
    movq  -24(%rbp), %rcx   # A
    leaq  (%rcx,%rax,8), %rbx  # row_ptr

    # Scalar loop over j
    xorl  %ebp, %ebp        # j = 0  (ebp is now free since rbp is only used for stack frame, but we can use it as j)
.Lj_loop:
    cmpq  -8(%rbp), %rbp    # j >= m?
    jge   .Lnext_i

    # s[j] += r[i] * A[i,j]
    movsd (%rbx,%rbp,8), %xmm1    # A[i,j]
    movsd (%r15,%rbp,8), %xmm2    # s[j]
    movaps %xmm5, %xmm3
    mulsd %xmm1, %xmm3            # r[i]*A[i,j]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r15,%rbp,8)

    # q[i] += A[i,j] * p[j]
    mulsd (%r13,%rbp,8), %xmm1    # A[i,j]*p[j]
    movsd (%r14,%r11,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%r11,8)

    incq  %rbp
    jmp   .Lj_loop

.Lnext_i:
    incq  %r11
    jmp   .Li_loop

.Ldone:
    # Restore callee-saved registers and return
    addq  $24, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
