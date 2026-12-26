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

    # Save original m and n
    movq %rdi, %rbx              # m
    movq %rsi, %rbp              # n

    # Load r base from stack (8(%rsp) after 6 pushes = 48 bytes)
    movq 48(%rsp), %rax          # r

    # ------------------------------------------------------------------
    # Step 1: Zero s[0..m-1]
    # ------------------------------------------------------------------
    xorl %ecx, %ecx              # j = 0
    movq %rcx, %r12              # r12 = j (index)

    # Vector zero for 4 doubles
    vxorps %ymm0, %ymm0, %ymm0

.zero_loop:
    cmpq %rbx, %r12              # j < m ?
    jge .zero_done
    leaq (%rcx,%r12,8), %r13     # offset to s[j]
    cmpq $4, %rbx
    jl .zero_scalar

    # Vector store 4 elements
    vmovupd %ymm0, (%rcx,%r12,8)
    addq $4, %r12
    cmpq %rbx, %r12
    jl .zero_loop
    jmp .zero_done

.zero_scalar:
    # scalar zero for remaining
    movsd %xmm0, (%rcx,%r12,8)
    incq %r12
    cmpq %rbx, %r12
    jl .zero_scalar

.zero_done:

    # ------------------------------------------------------------------
    # Step 2: Outer loop over i = 0..n-1
    # ------------------------------------------------------------------
    xorl %ebp, %ebp              # i = 0

.outer_loop:
    cmpq %rbp, %rsi              # i < n ?
    jge .done

    # Compute row pointer: A + i*m*8
    movq %rbx, %rax              # m
    imulq %rbp, %rax             # i*m
    shlq $3, %rax                # *8
    leaq (%rdx,%rax), %r13       # A_row = A + i*m*8

    # r_val = r[i]
    movsd (%rax,%rbp,8), %xmm0   # load r[i] (rax is wrong here, fix below)
    # Fix: use the saved r pointer in rax (we clobbered it)
    movq 48(%rsp), %rax
    movsd (%rax,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = {r[i], r[i], r[i], r[i]}

    # q[i] = 0.0
    vxorps %xmm1, %xmm1, %xmm1   # scalar 0.0
    movq %r8, %rax
    movsd %xmm1, (%rax,%rbp,8)

    # q_acc vector = 0
    vxorps %ymm2, %ymm2, %ymm2   # ymm2 = 0.0

    # Inner loop over j = 0..m-1, vector part
    xorl %r12d, %r12d            # j = 0
    leaq (%rcx,%r12,8), %r14     # s_ptr = &s[0]
    leaq (%r9,%r12,8), %r15      # p_ptr = &p[0]

.inner_loop:
    # Check if we can do 4 elements
    movq %rbx, %rax
    subq %r12, %rax              # remaining = m - j
    cmpq $4, %rax
    jl .inner_tail

    # Load 4 doubles from A_row, s, p
    vmovupd (%r13,%r12,8), %ymm3        # A_vec
    vmovupd (%r14), %ymm4               # s_vec
    vmovupd (%r15), %ymm5               # p_vec

    # s_vec = r_val * A_vec + s_vec
    vmulpd %ymm0, %ymm3, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r14)               # store back to s[j..j+3]

    # q_acc += A_vec * p_vec
    vmulpd %ymm3, %ymm5, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # advance pointers
    addq $32, %r14
    addq $32, %r15
    addq $4, %r12
    jmp .inner_loop

.inner_tail:
    # scalar tail for j..m-1
.inner_tail_loop:
    cmpq %rbx, %r12
    jge .inner_done

    # load A[i*m+j]
    movsd (%r13,%r12,8), %xmm3
    # load s[j]
    movsd (%rcx,%r12,8), %xmm4
    # r_val * A + s
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%r12,8)

    # load p[j]
    movsd (%r9,%r12,8), %xmm5
    # q_acc += A * p   (scalar)
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm1

    incq %r12
    jmp .inner_tail_loop

.inner_done:
    # Horizontal sum of ymm2 (4 doubles) -> add to q[i]
    # ymm2 = [a,b,c,d], sum = a+b+c+d
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2      # lower 128 = (a+c, b+d)
    vpshufd $0xEE, %xmm2, %xmm3     # shuffle to get (b+d, a+c)
    vaddsd %xmm2, %xmm3, %xmm4      # sum (low lane)
    vaddsd %xmm1, %xmm4, %xmm4      # add scalar tail contribution
    # store q[i]
    movq %r8, %rax
    movsd %xmm4, (%rax,%rbp,8)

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
