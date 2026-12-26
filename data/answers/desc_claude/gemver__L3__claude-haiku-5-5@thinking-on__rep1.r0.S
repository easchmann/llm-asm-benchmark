    .text
    .globl gemver
    .type  gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV register args:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
#   rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack (after return addr): w, x, y, z
#
# Register use:
#   r15 = n            rbp = n & ~1 (packed limit)
#   r14 = i (row)      rbx = current row pointer of A
#   rax = j (column)   r10 = w, r11 = x, r12 = y, r13 = z

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # stack args after 6 pushes: w=56, x=64, y=72, z=80
    movq 56(%rsp), %r10
    movq 64(%rsp), %r11
    movq 72(%rsp), %r12
    movq 80(%rsp), %r13

    movq %rdi, %r15
    testq %r15, %r15
    jle .Ldone

    movq %r15, %rbp
    andq $-2, %rbp

    # ---------------------------------------------------------
    # Step 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    xorl %r14d, %r14d
    movq %rsi, %rbx
.Lrow1:
    movsd (%rdx,%r14,8), %xmm2      # u1[i]
    movsd (%r8,%r14,8), %xmm3       # u2[i]
    unpcklpd %xmm2, %xmm2
    unpcklpd %xmm3, %xmm3
    xorl %eax, %eax
.Lj1v:
    cmpq %rbp, %rax
    jge .Lj1s
    movupd (%rcx,%rax,8), %xmm4     # v1[j..j+1]
    movupd (%r9,%rax,8), %xmm5      # v2[j..j+1]
    mulpd %xmm2, %xmm4
    mulpd %xmm3, %xmm5
    movupd (%rbx,%rax,8), %xmm6     # A[i][j..j+1]
    addpd %xmm4, %xmm6
    addpd %xmm5, %xmm6
    movupd %xmm6, (%rbx,%rax,8)
    addq $2, %rax
    jmp .Lj1v
.Lj1s:
    cmpq %r15, %rax
    jge .Lrow1_end
    movsd (%rcx,%rax,8), %xmm4
    movsd (%r9,%rax,8), %xmm5
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    movsd (%rbx,%rax,8), %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx,%rax,8)
.Lrow1_end:
    leaq (%rbx,%r15,8), %rbx
    incq %r14
    cmpq %r15, %r14
    jl .Lrow1

    # ---------------------------------------------------------
    # Step 2: x[j] += beta * sum_i A[i][j]*y[i]   (row-wise)
    # then    x[j] += z[j]
    # ---------------------------------------------------------
    xorl %r14d, %r14d
    movq %rsi, %rbx
.Lrow2:
    movsd (%r12,%r14,8), %xmm2      # y[i]
    mulsd %xmm1, %xmm2              # t = beta*y[i]
    unpcklpd %xmm2, %xmm2
    xorl %eax, %eax
.Lj2v:
    cmpq %rbp, %rax
    jge .Lj2s
    movupd (%rbx,%rax,8), %xmm4     # A[i][j..j+1]
    mulpd %xmm2, %xmm4
    movupd (%r11,%rax,8), %xmm5     # x[j..j+1]
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r11,%rax,8)
    addq $2, %rax
    jmp .Lj2v
.Lj2s:
    cmpq %r15, %rax
    jge .Lrow2_end
    movsd (%rbx,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r11,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11,%rax,8)
.Lrow2_end:
    leaq (%rbx,%r15,8), %rbx
    incq %r14
    cmpq %r15, %r14
    jl .Lrow2

    xorl %eax, %eax
.Lz:
    cmpq %r15, %rax
    jge .Lz_end
    movsd (%r11,%rax,8), %xmm4
    addsd (%r13,%rax,8), %xmm4
    movsd %xmm4, (%r11,%rax,8)
    incq %rax
    jmp .Lz
.Lz_end:

    # ---------------------------------------------------------
    # Step 3: w[i] += alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------
    xorl %r14d, %r14d
    movq %rsi, %rbx
.Lrow3:
    xorpd %xmm4, %xmm4              # packed accumulator
    xorl %eax, %eax
.Lj3v:
    cmpq %rbp, %rax
    jge .Lj3s
    movupd (%rbx,%rax,8), %xmm5
    movupd (%r11,%rax,8), %xmm6
    mulpd %xmm6, %xmm5
    addpd %xmm5, %xmm4
    addq $2, %rax
    jmp .Lj3v
.Lj3s:
    movapd %xmm4, %xmm5
    unpckhpd %xmm5, %xmm5           # high lane -> low lane
    addsd %xmm5, %xmm4              # reduce to low lane
    cmpq %r15, %rax
    jge .Lj3done
    movsd (%rbx,%rax,8), %xmm5
    mulsd (%r11,%rax,8), %xmm5
    addsd %xmm5, %xmm4
.Lj3done:
    mulsd %xmm0, %xmm4              # alpha * dot
    addsd (%r10,%r14,8), %xmm4      # + w[i]
    movsd %xmm4, (%r10,%r14,8)
    leaq (%rbx,%r15,8), %rbx
    incq %r14
    cmpq %r15, %r14
    jl .Lrow3

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
