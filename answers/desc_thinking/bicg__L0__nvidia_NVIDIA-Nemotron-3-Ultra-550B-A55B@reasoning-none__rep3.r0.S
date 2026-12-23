.text
.globl bicg
.type bicg, @function

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+8] = r
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r15    # m
    movq %rsi, %r14    # n
    movq %rdx, %r13    # A
    movq %rcx, %r12    # s
    movq %r8, %r11     # q
    movq %r9, %r10     # p
    movq 16(%rbp), %r9 # r

    # Initialize s[0..m-1] = 0.0
    testq %r15, %r15
    jle .Linit_s_done
    xorq %rax, %rax
    xorpd %xmm0, %xmm0
.Linit_s_loop:
    movapd %xmm0, (%r12,%rax,8)
    addq $2, %rax
    cmpq %r15, %rax
    jl .Linit_s_loop
.Linit_s_done:

    # Initialize q[0..n-1] = 0.0
    testq %r14, %r14
    jle .Louter_loop_end
    xorq %rdi, %rdi            # i = 0
    xorpd %xmm0, %xmm0
.Linit_q_loop:
    movapd %xmm0, (%r11,%rdi,8)
    addq $2, %rdi
    cmpq %r14, %rdi
    jl .Linit_q_loop

    # Main computation loops
    xorq %rdi, %rdi            # i = 0
.Louter_loop:
    # Load r[i]
    movsd (%r9,%rdi,8), %xmm10
    movapd %xmm10, %xmm11      # broadcast r[i] for s update

    # q[i] accumulator
    xorpd %xmm12, %xmm12

    # Pointers
    leaq (%r13,%rdi,8), %rax   # A + i*m (will multiply by m later)
    imulq %r15, %rax           # rax = A + i*m*8? Wait, r13 is A (bytes), rdi is i.
    # Better: A[i*m] address = A + i*m*8
    # r13 = A, r15 = m, rdi = i
    movq %r15, %rax
    imulq %rdi, %rax           # rax = i*m
    leaq (%r13,%rax,8), %rax   # %rax = &A[i*m]

    movq %r10, %rbx            # %rbx = p
    movq %r12, %rcx            # %rcx = s

    xorq %rsi, %rsi            # j = 0

    # Vectorized inner loop (process 2 doubles per iteration)
    movq %r15, %rdx
    shrq $1, %rdx              # m/2
    testq %rdx, %rdx
    jz .Linner_scalar

.Linner_vector:
    # Load A[i*m + j] (2 doubles)
    movapd (%rax,%rsi,8), %xmm0
    # Load p[j] (2 doubles)
    movapd (%rbx,%rsi,8), %xmm1

    # q[i] += A * p
    mulpd %xmm1, %xmm0
    addpd %xmm0, %xmm12

    # s[j] += r[i] * A
    mulpd %xmm11, %xmm0        # xmm0 was overwritten by mulpd above. Need to reload A.
    # Reload A
    movapd (%rax,%rsi,8), %xmm0
    mulpd %xmm11, %xmm0
    addpd %xmm0, (%rcx,%rsi,8)

    addq $2, %rsi
    decq %rdx
    jnz .Linner_vector

.Linner_scalar:
    # Handle odd m
    testb $1, %r15b
    jz .Lhorizontal_add
    # j = m-1
    leaq -8(%rax,%r15,8), %rdx      # &A[i*m + m-1]
    movsd (%rdx), %xmm0
    movsd (%rbx,%r15,8), %xmm1      # p[m-1]
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm12             # q[i] += ...

    mulsd %xmm10, %xmm0             # r[i] * A
    addsd %xmm0, (%rcx,%r15,8)      # s[m-1] += ...

.Lhorizontal_add:
    # Sum xmm12 (q[i] partial sums) and store to q[i]
    movapd %xmm12, %xmm0
    unpckhpd %xmm12, %xmm0         # xmm0 = [xmm12[1], xmm12[1]]? No.
    # haddpd %xmm12, %xmm12        # xmm12[0] += xmm12[1]
    # Use haddpd for horizontal add
    haddpd %xmm12, %xmm12
    movsd %xmm12, (%r11,%rdi,8)    # q[i]

    # Next i
    incq %rdi
    cmpq %r14, %rdi
    jl .Louter_loop

.Louter_loop_end:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
