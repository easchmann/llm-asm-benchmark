.section .text
.balign 16
.globl bicg
.type bicg, @function

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+8] = r
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12         # m
    movq %rsi, %r13         # n
    movq %rdx, %r14         # A
    movq %rcx, %r15         # s
    movq %r8, %rbx          # q
    movq %r9, %r11          # p
    movq 16(%rbp), %r10     # r

    # --- Initialize s[0..m-1] = 0.0 ---
    testq %r12, %r12
    jle .L_init_s_done
    xorl %eax, %eax
    xorps %xmm0, %xmm0
.L_init_s_loop:
    movups %xmm0, (%r15,%rax)
    addq $16, %rax
    cmpq %r12, %rax
    jl .L_init_s_loop
.L_init_s_done:

    # --- Initialize q[0..n-1] = 0.0 and main computation ---
    testq %r13, %r13
    jle .L_main_done
    xorq %rax, %rax         # i = 0

.L_outer_loop:
    # q[i] = 0.0
    movsd %xmm0, (%rbx,%rax,8)

    # Load r[i]
    movsd (%r10,%rax,8), %xmm5
    movapd %xmm5, %xmm6     # xmm6 holds r[i] for FMA
    # xmm5 for non-FMA s update broadcast (low 64bits)
    # We only need low 64 bits for non-FMA mulpd.
    # Keep r[i] in xmm5 (xmm5[63:0] = r[i])

    # Initialize accumulator for q[i]
    xorpd %xmm7, %xmm7

    testq %r12, %r12
    jle .L_inner_done

    xorq %rcx, %rcx         # j = 0

.L_inner_loop:
    # Load A[i*m + j] (2 doubles)
    movupd (%r14,%rcx,8), %xmm1

    # --- Update s[j:j+1] += r[i] * A[i*m + j] ---
    vfmadd231pd %xmm6, %xmm1, (%r15,%rcx,8)

    # --- Accumulate q[i] += A[i*m + j] * p[j] ---
    movupd (%r11,%rcx,8), %xmm2
    vfmadd231pd %xmm1, %xmm2, %xmm7

    addq $2, %rcx
    cmpq %r12, %rcx
    jl .L_inner_loop

.L_inner_done:
    # Horizontal add xmm7 to get q[i]
    vhaddpd %xmm7, %xmm7, %xmm7
    movsd %xmm7, (%rbx,%rax,8)

    addq $1, %rax
    cmpq %r13, %rax
    jl .L_outer_loop

.L_main_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size bicg, .-bicg
