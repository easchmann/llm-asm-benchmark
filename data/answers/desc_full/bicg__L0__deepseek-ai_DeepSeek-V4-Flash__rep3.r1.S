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
    #   16(%rbp) = r

    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    # Save pointers
    movq  %rdi, -16(%rbp)    # m
    movq  %rsi, -8(%rbp)     # n
    movq  %r9, %r12          # p
    movq  16(%rbp), %r13     # r

    # Zero s[0..m-1]
    xorl  %eax, %eax
    xorpd %xmm0, %xmm0
.Lzero_s:
    movsd %xmm0, (%rcx,%rax,8)
    incq  %rax
    cmpq  %rdi, %rax
    jl    .Lzero_s

    # Main i loop
    xorl  %r14d, %r14d       # i = 0
.Li_loop:
    cmpq  %rsi, %r14
    jge   .Ldone

    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8,%r14,8)

    # Load r[i]
    movsd (%r13,%r14,8), %xmm5

    # Row base = A + i*m
    movq  -16(%rbp), %rax    # m
    imulq %r14, %rax
    leaq  (%rdx,%rax,8), %r15    # row_ptr

    # Scalar loop over j
    xorl  %ebx, %ebx         # j = 0
.Lj_loop:
    cmpq  -16(%rbp), %rbx    # j >= m?
    jge   .Lnext_i

    # s[j] += r[i] * A[i,j]
    movsd (%r15,%rbx,8), %xmm1    # A[i,j]
    movsd (%rcx,%rbx,8), %xmm2    # s[j]
    movsd %xmm5, %xmm3
    mulsd %xmm1, %xmm3            # r[i]*A[i,j]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx,%rbx,8)

    # q[i] += A[i,j] * p[j]
    mulsd (%r12,%rbx,8), %xmm1    # A[i,j]*p[j]
    movsd (%r8,%r14,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%r14,8)

    incq  %rbx
    jmp   .Lj_loop

.Lnext_i:
    incq  %r14
    jmp   .Li_loop

.Ldone:
    # Restore registers and return
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
