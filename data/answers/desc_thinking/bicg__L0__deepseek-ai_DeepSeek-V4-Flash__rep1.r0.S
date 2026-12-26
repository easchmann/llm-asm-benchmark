    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rbp) = r

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve original values
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = s
    movq %r8, %rbx           # rbx = q
    movq %r9, %r10           # r10 = p
    movq 16(%rbp), %r11      # r11 = r (note: 8(%rbp) is return address, 16(%rbp) is first arg)

    # Initialize s[0..m-1] = 0.0
    xorps %xmm0, %xmm0       # zero vector
    movq %r12, %rax
    testq %rax, %rax
    je .Linit_done
    movq %rax, %rdx
    shrq $3, %rdx            # vector count (8 elements per iteration)
    je .Linit_scalar
    xorl %ecx, %ecx
.Linit_vector:
    movapq %xmm0, (%r15,%rcx,8)
    movapq %xmm0, 16(%r15,%rcx,8)
    movapq %xmm0, 32(%r15,%rcx,8)
    movapq %xmm0, 48(%r15,%rcx,8)
    addq $8, %rcx
    decq %rdx
    jne .Linit_vector
    movq %rcx, %rax
.Linit_scalar:
    leaq (%r15,%rax,8), %rdx
    subq %rax, %r12
    testq %r12, %r12
    je .Linit_done
.Linit_loop:
    movsd %xmm0, (%rdx)
    addq $8, %rdx
    decq %r12
    jne .Linit_loop
.Linit_done:
    movq 8(%rbp), %r12       # restore m
    movq 16(%rbp), %r13      # restore n (not used here, but reserved)

    # Main loops
    xorl %r15d, %r15d        # i = 0 (loop over n)
.Lq_loop:
    # q[i] = 0.0
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rbx,%r15,8)

    # Inner loop over j = 0..m-1
    xorl %r8d, %r8d          # j = 0
    movq %r14, %rax          # A_row = A + i*m
    movq %r13, %rdx
    imulq %r12, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    
    # Load r[i]
    movsd (%r11,%r15,8), %xmm1
    shufpd $0, %xmm1, %xmm1   # broadcast r[i]

    # Accumulate q[i] and s[j] for this row
    xorps %xmm2, %xmm2        # q_accum = 0.0

    # Check for 8-element vectorization
    movq %r12, %rcx
    shrq $3, %rcx
    je .Lrow_scalar

    xorl %r9d, %r9d
.Lrow_vector:
    # Load A elements (4 doubles)
    movapd (%rax,%r9,8), %xmm3    # A[j..j+1]
    movapd 16(%rax,%r9,8), %xmm4  # A[j+2..j+3]
    movapd (%r10,%r9,8), %xmm5    # p[j..j+1]
    movapd 16(%r10,%r9,8), %xmm6  # p[j+2..j+3]
    
    # q_accum += A * p
    mulpd %xmm5, %xmm3
    mulpd %xmm6, %xmm4
    addpd %xmm3, %xmm2
    addpd %xmm4, %xmm2

    # s[j] += r[i] * A[j]
    movapd (%r15,%r9,8), %xmm7    # s[j..j+1]
    movapd 16(%r15,%r9,8), %xmm8  # s[j+2..j+3]
    movapd (%rax,%r9,8), %xmm3    # reload A
    movapd 16(%rax,%r9,8), %xmm4
    mulpd %xmm1, %xmm3            # r*A
    mulpd %xmm1, %xmm4
    addpd %xmm3, %xmm7
    addpd %xmm4, %xmm8
    movapd %xmm7, (%r15,%r9,8)
    movapd %xmm8, 16(%r15,%r9,8)
    
    addq $4, %r9
    decq %rcx
    jne .Lrow_vector

    # Process remaining 0-3 elements
    movq %r12, %rcx
    andq $7, %rcx
    je .Lrow_done
.Lrow_tail:
    movsd (%rax,%r9,8), %xmm3    # A[j]
    movsd (%r10,%r9,8), %xmm4    # p[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    # s[j] update
    movsd (%r15,%r9,8), %xmm5
    movsd (%rax,%r9,8), %xmm3    # reload A
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r15,%r9,8)
    incq %r9
    decq %rcx
    jne .Lrow_tail
    jmp .Lrow_done

.Lrow_scalar:
    xorl %r9d, %r9d
.Lrow_scalar_loop:
    movsd (%rax,%r9,8), %xmm3    # A[j]
    movsd (%r10,%r9,8), %xmm4    # p[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    # s[j] update
    movsd (%r15,%r9,8), %xmm5
    movsd (%rax,%r9,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm5
    movsd %xmm5, (%r15,%r9,8)
    incq %r9
    cmpq %r12, %r9
    jne .Lrow_scalar_loop

.Lrow_done:
    # Store q[i]
    movsd %xmm2, (%rbx,%r15,8)
    
    incq %r15
    cmpq %r13, %r15
    jne .Lq_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
