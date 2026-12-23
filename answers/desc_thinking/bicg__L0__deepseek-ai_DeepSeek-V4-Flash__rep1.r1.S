    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rbp)=r

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original arguments in callee-saved
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq %r9, %r10           # p
    movq 16(%rbp), %r11      # r

    # Initialize s[0..m-1] = 0.0
    xorps %xmm0, %xmm0
    movq %r12, %rax
    testq %rax, %rax
    je .Linit_done
    movq %rax, %rcx
    shrq $3, %rcx            # vectorized for 8 doubles at a time
    je .Linit_scalar
    xorl %edx, %edx
.Linit_vector:
    movapd %xmm0, (%r15,%rdx,8)
    movapd %xmm0, 16(%r15,%rdx,8)
    movapd %xmm0, 32(%r15,%rdx,8)
    movapd %xmm0, 48(%r15,%rdx,8)
    movapd %xmm0, 56(%r15,%rdx,8)
    addq $8, %rdx
    decq %rcx
    jne .Linit_vector
    movq %rdx, %rax
.Linit_scalar:
    leaq (%r15,%rax,8), %rcx
    subq %rax, %r12
    testq %r12, %r12
    je .Linit_done
.Linit_loop:
    movsd %xmm0, (%rcx)
    addq $8, %rcx
    decq %r12
    jne .Linit_loop
.Linit_done:
    movq %rdi, %r12          # restore m (it was clobbered in init)

    # Main loop over i (rows)
    xorl %r8d, %r8d          # i = 0 (use r8 as i)
.Lq_loop:
    # q[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rbx,%r8,8)

    # Compute A_row = A + i*m
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9  # r9 = A_row

    # Load r[i] and broadcast
    movsd (%r11,%r8,8), %xmm1
    shufpd $0, %xmm1, %xmm1

    # Inner loop over j = 0..m-1
    xorl %ecx, %ecx          # j = 0
    # q_accum = 0.0
    xorps %xmm2, %xmm2

    # Check if we can vectorize by 4 doubles
    movq %r12, %rax
    shrq $2, %rax            # number of 4-element groups
    je .Lrow_scalar

    xorl %edx, %edx          # j loop counter for vector part
.Lrow_vector:
    movapd (%r9,%rdx,8), %xmm3
    movapd 16(%r9,%rdx,8), %xmm4
    movapd (%r10,%rdx,8), %xmm5
    movapd 16(%r10,%rdx,8), %xmm6

    # q_accum += A * p
    mulpd %xmm5, %xmm3
    mulpd %xmm6, %xmm4
    addpd %xmm3, %xmm2
    addpd %xmm4, %xmm2

    # s[j] += r[i] * A[j]
    movapd (%r15,%rdx,8), %xmm7
    movapd 16(%r15,%rdx,8), %xmm8
    movapd (%r9,%rdx,8), %xmm3
    movapd 16(%r9,%rdx,8), %xmm4
    mulpd %xmm1, %xmm3
    mulpd %xmm1, %xmm4
    addpd %xmm3, %xmm7
    addpd %xmm4, %xmm8
    movapd %xmm7, (%r15,%rdx,8)
    movapd %xmm8, 16(%r15,%rdx,8)

    addq $4, %rdx
    decq %rax
    jne .Lrow_vector

    # Remainder after vector loop
    movq %r12, %rax
    andq $3, %rax
    je .Lrow_done

.Lrow_tail:
    movsd (%r9,%rdx,8), %xmm3
    movsd (%r10,%rdx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    # s[j]
    movsd (%r15,%rdx,8), %xmm5
    movsd (%r9,%rdx,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r15,%rdx,8)
    incq %rdx
    decq %rax
    jne .Lrow_tail
    jmp .Lrow_done

.Lrow_scalar:
    xorl %edx, %edx
.Lrow_scalar_loop:
    movsd (%r9,%rdx,8), %xmm3
    movsd (%r10,%rdx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    # s[j]
    movsd (%r15,%rdx,8), %xmm5
    movsd (%r9,%rdx,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r15,%rdx,8)
    incq %rdx
    cmpq %r12, %rdx
    jne .Lrow_scalar_loop

.Lrow_done:
    # Store q[i]
    movsd %xmm2, (%rbx,%r8,8)

    incq %r8
    cmpq %r13, %r8
    jne .Lq_loop

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
