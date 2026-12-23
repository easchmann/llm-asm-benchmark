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

    # Save original arguments
    movq %rdi, %rbx              # m
    movq %rsi, %rbp              # n
    movq %rdx, %r14              # A
    movq %rcx, %r15              # s
    movq %r8, %r12               # q
    movq %r9, %r13               # p
    movq 48(%rsp), %rax          # r (after 6 pushes, offset 48)
    movq %rax, %r11              # keep r base in %r11

    # ------------------------------------------------------------------
    # Step 1: Zero s[0..m-1]
    # ------------------------------------------------------------------
    xorl %ecx, %ecx              # j = 0
    vxorps %ymm0, %ymm0, %ymm0   # zero vector

.zero_loop:
    cmpq %rbx, %rcx              # j < m ?
    jge .zero_done

    movq %rbx, %rdx
    subq %rcx, %rdx              # remaining = m - j
    cmpq $4, %rdx
    jl .zero_scalar

    vmovupd %ymm0, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .zero_loop

.zero_scalar:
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

    # r_val = r[i] in %xmm8 (broadcast)
    movsd (%r11,%rbp,8), %xmm8
    vbroadcastsd %xmm8, %ymm8    # ymm8 = {r[i], r[i], r[i], r[i]}

    # q[i] = 0.0
    vxorps %xmm1, %xmm1, %xmm1   # scalar 0.0
    movsd %xmm1, (%r12,%rbp,8)

    # q_acc vector = 0
    vxorps %ymm2, %ymm2, %ymm2   # ymm2 = 0.0
    vxorps %xmm3, %xmm3, %xmm3   # scalar q_acc for tail

    # Inner loop over j = 0..m-1
    xorl %ecx, %ecx              # j = 0

.inner_loop:
    movq %rbx, %rax
    subq %rcx, %rax              # remaining = m - j
    cmpq $4, %rax
    jl .inner_tail

    # Load 4 doubles from A_row, s, p
    vmovupd (%rdx,%rcx,8), %ymm4        # A_vec
    vmovupd (%r15,%rcx,8), %ymm5        # s_vec
    vmovupd (%r13,%rcx,8), %ymm6        # p_vec

    # s_vec = r_val * A_vec + s_vec
    vmulpd %ymm8, %ymm4, %ymm7
    vaddpd %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%rcx,8)

    # q_acc += A_vec * p_vec
    vmulpd %ymm4, %ymm6, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2

    addq $4, %rcx
    jmp .inner_loop

.inner_tail:
.inner_tail_loop:
    cmpq %rbx, %rcx
    jge .inner_done

    # scalar: A_val = A_row[j]
    movsd (%rdx,%rcx,8), %xmm4

    # s[j] = r_val * A_val + s[j]
    movsd (%r15,%rcx,8), %xmm5
    mulsd %xmm8, %xmm4          # A_val * r_val
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r15,%rcx,8)

    # q_acc += A_val * p[j]
    movsd (%r13,%rcx,8), %xmm6
    mulsd %xmm6, %xmm4          # A_val * p[j]
    addsd %xmm4, %xmm3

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

    incq %rbp
    jmp .outer_loop

.done:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
