.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing registers
    movq 8(%rsp), %r10          # r10 = r

    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12              # r12 = m
    movq %rsi, %r13              # r13 = n
    movq %rdx, %r14              # r14 = A
    movq %rcx, %r15              # r15 = s
    movq %r8, %rbx               # rbx = q
    movq %r9, %rbp               # rbp = p

    # Initialize s to zero (vectorized)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
    movq %r12, %rcx
    shrq $2, %rcx                # rcx = m / 4
    testq %rcx, %rcx
    jz 1f
.Linit_vec:
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    decq %rcx
    jnz .Linit_vec
1:
    movq %r12, %rcx
    andq $3, %rcx                # rcx = m % 4
    testq %rcx, %rcx
    jz .Linit_done
.Linit_scalar:
    movq $0, (%r15,%rax,8)
    incq %rax
    decq %rcx
    jnz .Linit_scalar
.Linit_done:

    # Outer loop over i (0 to n-1)
    xorq %r11, %r11              # r11 = i
.Louter_loop:
    cmpq %r13, %r11
    jge .Louter_done

    # Broadcast r[i] to ymm0
    vmovsd (%r10,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # q_i scalar accumulator (xmm6)
    vxorpd %xmm6, %xmm6, %xmm6

    # q_i vector accumulator (ymm1)
    vxorpd %ymm1, %ymm1, %ymm1

    # Compute base address of A row i: A + i*m*8
    movq %r11, %rdx
    imulq %r12, %rdx
    leaq (%r14,%rdx,8), %rdx     # rdx = &A[i*m]

    # Inner loop over j (0 to m-1)
    xorq %rax, %rax
.Linner_loop:
    cmpq %r12, %rax
    jge .Linner_done

    # Check if at least 4 elements remain
    movq %r12, %rcx
    subq %rax, %rcx
    cmpq $4, %rcx
    jl .Linner_scalar

    # Vectorized body (4 doubles)
    vmovupd (%rdx,%rax,8), %ymm2      # load A[i*m + j .. j+3]
    vmovupd (%rbp,%rax,8), %ymm3      # load p[j .. j+3]

    # q_i += A * p
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm1, %ymm4, %ymm1

    # s += r[i] * A
    vmulpd %ymm2, %ymm0, %ymm4
    vmovupd (%r15,%rax,8), %ymm5      # load s[j .. j+3]
    vaddpd %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%r15,%rax,8)      # store s[j .. j+3]

    addq $4, %rax
    jmp .Linner_loop

.Linner_scalar:
    # Scalar remainder for one element
    movsd (%rdx,%rax,8), %xmm2        # A[i*m + j]
    mulsd (%rbp,%rax,8), %xmm2        # A * p
    addsd %xmm2, %xmm6                # accumulate q_i scalar

    movsd (%rdx,%rax,8), %xmm3        # A[i*m + j]
    mulsd %xmm0, %xmm3                # r[i] * A
    addsd (%r15,%rax,8), %xmm3        # + s[j]
    movsd %xmm3, (%r15,%rax,8)        # store s[j]

    incq %rax
    jmp .Linner_loop

.Linner_done:
    # Horizontal sum of ymm1 (4 doubles) and add to xmm6
    vextractf128 $1, %ymm1, %xmm7     # high 128 bits
    vaddpd %xmm1, %xmm7, %xmm1        # xmm1 = low + high (2 doubles)
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1[0] = sum of the two doubles
    addsd %xmm1, %xmm6                # add to scalar accumulator

    # Store q[i]
    movsd %xmm6, (%rbx,%r11,8)

    incq %r11
    jmp .Louter_loop

.Louter_done:

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
