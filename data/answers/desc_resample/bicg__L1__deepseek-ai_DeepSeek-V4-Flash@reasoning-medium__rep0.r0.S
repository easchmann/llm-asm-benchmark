.text
.globl bicg
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# System V calling convention: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r on stack
bicg:
    # Load r pointer from stack (before we push anything)
    movq 8(%rsp), %r11          # r = *(rsp+8)

    # Save callee-saved registers (rbp, rbx, r12-r15)
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved / dedicated registers
    movq %rdi, %r12             # m
    movq %rsi, %r13             # n
    movq %rdx, %r14             # A
    movq %rcx, %r15             # s
    movq %r8,  %rbx             # q
    movq %r9,  %rbp             # p

    # Zero all m elements of s
    movq %r15, %rdi             # destination
    xorl %eax, %eax             # fill value = 0
    movq %r12, %rcx             # count = m
    rep stosq                   # store 8*m bytes (m doubles) of zero

    # Compute row stride in bytes: step = m * 8
    movq %r12, %rdx
    shlq $3, %rdx               # rdx = step (bytes per row)

    # Outer loop over rows (i = n down to 1)
    movq %r13, %rcx             # loop counter = n
.Louter:
    testq %rcx, %rcx
    jz .Ldone

    # Load r[i] into xmm1 (scalar)
    movsd (%r11), %xmm1

    # Initialize dot product accumulator to 0
    xorpd %xmm0, %xmm0

    # Set up inner loop (over columns j = 0 .. m-1)
    movq %r12, %rsi             # j = m
    movq %r14, %r9              # row_ptr = A + i*m (current row)
    movq %rbp, %r8              # p_ptr = p
    movq %r15, %r10             # s_ptr = s

.Linner:
    # row_val = row_ptr[0]
    movsd (%r9), %xmm2
    # p_val   = p_ptr[0]
    movsd (%r8), %xmm3
    # dot += row_val * p_val
    movapd %xmm2, %xmm4
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm0

    # s[j] += r[i] * row_val
    movsd  (%r10), %xmm4        # old s[j]
    mulsd  %xmm1, %xmm2         # xmm2 = r[i] * row_val
    addsd  %xmm2, %xmm4         # new s[j]
    movsd  %xmm4, (%r10)        # store back

    # Advance pointers
    addq $8, %r9                # row_ptr += 1
    addq $8, %r8                # p_ptr += 1
    addq $8, %r10               # s_ptr += 1

    decq %rsi
    jnz .Linner

    # Store dot product result to q[i]
    movsd %xmm0, (%rbx)
    addq  $8, %rbx              # q_ptr += 1

    # Move to next row
    addq %rdx, %r14             # A += step
    addq $8,   %r11             # r_ptr += 1

    decq %rcx
    jnz .Louter

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
