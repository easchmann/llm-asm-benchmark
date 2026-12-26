    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # s
    movq %r8, %rbx       # q
    movq %r9, %rbp       # p
    movq 56(%rsp), %r10  # r (6th argument)

    # Zero the array s (length m)
    movq $0, %rdi
    leaq -4(%r12), %rax  # limit = m - 4
    cmpq %rax, %rdi
    jg .Lzero_scalar
.Lzero_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rdi,8)
    addq $4, %rdi
    cmpq %rax, %rdi
    jle .Lzero_vec
.Lzero_scalar:
    cmpq %r12, %rdi
    jge .Lzero_done
.Lzero_scalar_loop:
    movq $0, (%r15,%rdi,8)
    incq %rdi
    cmpq %r12, %rdi
    jl .Lzero_scalar_loop
.Lzero_done:

    # Outer loop over rows i = 0 .. n-1
    movq %r14, %r8       # A_ptr = A (will advance to next row after each iteration)
    movq $0, %rsi        # i = 0

.Louter:
    cmpq %r13, %rsi
    jge .Ldone

    # Set pointers to the beginning of the current row for s and p
    movq %r15, %rdx      # s_ptr = s
    movq %rbp, %r9       # p_ptr = p

    # Clear accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # vector q accumulator
    vxorpd %xmm6, %xmm6, %xmm6   # scalar tail q accumulator

    # Broadcast r[i] into all lanes of ymm1
    vbroadcastsd (%r10,%rsi,8), %ymm1

    # Inner loop over j
    movq $0, %rdi
    leaq -4(%r12), %rax   # limit = m - 4
    cmpq %rax, %rdi
    jg .Linner_scalar

.Linner_vec:
    vmovupd (%r8), %ymm2        # A[j..j+3]
    vmovupd (%r9), %ymm3        # p[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4  # A * p
    vaddpd %ymm4, %ymm0, %ymm0  # q_acc += A * p

    vmovupd (%rdx), %ymm4       # s[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm5  # r * A
    vaddpd %ymm4, %ymm5, %ymm4  # s = s + r * A
    vmovupd %ymm4, (%rdx)

    addq $32, %r8
    addq $32, %r9
    addq $32, %rdx
    addq $4, %rdi
    cmpq %rax, %rdi
    jle .Linner_vec

.Linner_scalar:
    cmpq %r12, %rdi
    jge .Linner_end
.Linner_scalar_loop:
    movsd (%r8), %xmm3          # a
    movsd (%r9), %xmm5          # p_j
    movsd (%rdx), %xmm4         # s_j

    mulsd %xmm5, %xmm3          # a * p_j
    addsd %xmm3, %xmm6          # q_tail += a * p_j

    movsd (%r8), %xmm3          # reload a
    mulsd %xmm1, %xmm3          # r * a
    addsd %xmm3, %xmm4          # s_j += r * a
    movsd %xmm4, (%rdx)

    addq $8, %r8
    addq $8, %r9
    addq $8, %rdx
    incq %rdi
    cmpq %r12, %rdi
    jl .Linner_scalar_loop

.Linner_end:
    # Reduce vector q accumulator to a scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd %xmm6, %xmm0          # add scalar tail contributions
    movsd %xmm0, (%rbx,%rsi,8)  # q[i] = ...

    incq %rsi
    # r8 already points to the next row because both loops advanced it
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size bicg, .-bicg
