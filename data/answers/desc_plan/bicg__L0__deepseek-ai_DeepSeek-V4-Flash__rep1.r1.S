.globl bicg
.text

bicg:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original m, n, and arguments we need
    movq %rdi, %rbx              # m
    movq %rsi, %rbp              # n
    movq %rdx, %r14              # A
    movq %rcx, %r15              # s
    movq %r8, %r12               # q
    movq %r9, %r13               # p
    movq 48(%rsp), %rax          # r (after 6 pushes, offset 48)

    # ------------------------------------------------------------------
    # Step 1: Zero s[0..m-1]
    # ------------------------------------------------------------------
    xorl %ecx, %ecx              # j = 0
    vxorps %ymm0, %ymm0, %ymm0   # zero vector

.zero_loop:
    cmpq %rbx, %rcx              # j < m ?
    jge .zero_done
    
    # Check if we can do 4 elements at once
    movq %rbx, %rdx
    subq %rcx, %rdx              # remaining = m - j
    cmpq $4, %rdx
    jl .zero_scalar

    # Vector store 4 elements
    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .zero_loop

.zero_scalar:
    # Scalar store
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .zero_loop

.zero_done:

    # ------------------------------------------------------------------
    # Step 2: Outer loop over i = 0..n-1
    # ------------------------------------------------------------------
    xorl %ebp, %ebp              # i = 0

.outer_loop:
    cmpq %rbp, %rbp              # i < n ?
    jge .done

    # Compute row pointer: A + i*m*8
    movq %rbx, %rax              # m
    imulq %rbp, %rax             # i*m
    shlq $3, %rax                # *8
    leaq (%r14,%rax), %rdx       # A_row = A + i*m*8

    # r_val = r[i]
    movq 48(%rsp), %rax          # reload r base
    movsd (%rax,%rbp,8), %xmm0   # r[i]
    vbroadcastsd %xmm0, %ymm0    # ymm0 = {r[i], r[i], r[i], r[i]}

    # q[i] = 0.0
    vxorps %xmm1, %xmm1, %xmm1   # scalar 0.0
    movsd %xmm1, (%r12,%rbp,8)

    # q_acc vector = 0
    vxorps %ymm2, %ymm2, %ymm2   # ymm2 = 0.0
    vxorps %xmm3, %xmm3, %xmm3   # scalar q_acc for tail

    # Inner loop over j = 0..m-1
    xorl %ecx, %ecx              # j = 0

.inner_loop:
    # Check if we can do 4 elements
    movq %rbx, %rax
    subq %rcx, %rax              # remaining = m - j
    cmpq $4, %rax
    jl .inner_tail

    # Load 4 doubles from A_row, s, p
    vmovupd (%rdx,%rcx,8), %ymm4        # A_vec
    vmovupd (%r15,%rcx,8), %ymm5        # s_vec
    vmovupd (%r13,%rcx,8), %ymm6        # p_vec

    # s_vec = r_val * A_vec + s_vec
    vmulpd %ymm0, %ymm4, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rcx,8)         # store back to s[j..j+3]

    # q_acc += A_vec * p_vec
    vmulpd %ymm4, %ymm6, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2

    # advance j
    addq $4, %rcx
    jmp .inner_loop

.inner_tail:
    # Scalar tail for remaining j
.inner_tail_loop:
    cmpq %rbx, %rcx
    jge .inner_done

    # load A_row[j]
    movsd (%rdx,%rcx,8), %xmm4
    # load s[j]
    movsd (%r15,%rcx,8), %xmm5
    # s[j] = r_val * A_row[j] + s[j]
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r15,%rcx,8)

    # load p[j]
    movsd (%r13,%rcx,8), %xmm6
    # q_acc += A_row[j] * p[j]  (using original A_row[j] value)
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3

    incq %rcx
    jmp .inner_tail_loop

.inner_done:
    # Horizontal sum of ymm2 (4 doubles) -> add to q[i]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm2, %xmm4, %xmm2      # lower 128 = (a+c, b+d)
    vpermilpd $0x01, %xmm2, %xmm4   # swap = (b+d, a+c)
    vaddsd %xmm2, %xmm4, %xmm4      # sum = a+b+c+d
    vaddsd %xmm3, %xmm4, %xmm4      # add scalar tail contribution
    movsd %xmm4, (%r12,%rbp,8)      # store q[i]

    # next i
    incq %rbp
    jmp .outer_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

    vzeroupper
    ret
