.text
.globl bicg
bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r (at 8(%rsp))
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load r from stack: 8(%rbp) originally, but after pushes it's at 48(%rbp)
    movq 48(%rbp), %r10          # r = pointer to r

    # Keep pointers in callee-saved registers for the whole function
    movq %rdx, %r14               # A
    movq %rcx, %r15               # s
    movq %r8, %rbx                # q
    movq %r9, %r12                # p
    movq %r10, %r13               # r

    # Local copies of dimensions
    movq %rdi, %r11               # m

    # Initialize s[0..m-1] to zero
    xorl %eax, %eax
    pxor %xmm0, %xmm0
.Lzero_s:
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq %r11, %rax
    jb .Lzero_s

    # Outer loop over rows i=0..n-1
    xorl %r8d, %r8d               # i = 0
.Lrow_loop:
    cmpq %rsi, %r8                # i < n? (use original n from rsi)
    jge .Ldone

    # Compute row pointer: A + i*m
    movq %r8, %rax
    imulq %r11, %rax
    leaq (%r14,%rax,8), %r10       # row = A + i*m

    # q[i] = sum_{j=0..m-1} A[i][j]*p[j]
    xorl %r9d, %r9d                # j = 0
    xorpd %xmm1, %xmm1             # sum
.Lq_inner:
    movsd (%r10,%r9,8), %xmm2      # A[i][j]
    movsd (%r12,%r9,8), %xmm3      # p[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq %r9
    cmpq %r11, %r9
    jb .Lq_inner

    # store q[i]
    movsd %xmm1, (%rbx,%r8,8)

    # Now inner loop over j: s[j] += r[i] * A[i][j]
    movsd (%r13,%r8,8), %xmm4      # r[i]
    xorl %r9d, %r9d                # j = 0
.Ls_inner:
    movsd (%r10,%r9,8), %xmm5      # A[i][j]
    mulsd %xmm4, %xmm5
    addsd (%r15,%r9,8), %xmm5
    movsd %xmm5, (%r15,%r9,8)
    incq %r9
    cmpq %r11, %r9
    jb .Ls_inner

    incq %r8                       # i++
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
