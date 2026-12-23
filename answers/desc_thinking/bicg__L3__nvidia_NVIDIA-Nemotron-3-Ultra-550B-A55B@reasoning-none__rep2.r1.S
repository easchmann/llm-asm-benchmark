.file   "bicg.S"
.text
.balign 16
.globl  bicg
.type   bicg, @function
bicg:
    # System V AMD64 ABI calling convention:
    # RDI = m (long)
    # RSI = n (long)
    # RDX = A (const double *)
    # RCX = s (double *)
    # R8  = q (double *)
    # R9  = p (const double *)
    # [RSP+8] = r (const double *)  <-- 6th argument on stack

    # Prologue: Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers for preservation across loops
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8, %rbp         # rbp = q
    movq    %r9, %rbx         # rbx = p
    movq    48(%rsp), %rdi    # rdi = r (6th arg at rsp+8 + 40 bytes pushed = rsp+48)

    #--------------------------------------------------------------------------
    # Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # Loop over rows i (outer), columns j (inner).
    #--------------------------------------------------------------------------

    # Initialize s[0..m-1] to 0.0
    testq   %r12, %r12
    jle     .L_init_q         # Should not happen (m>=1), but safe
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_init_s_vec:
    cmpq    %r12, %rax
    jae     .L_init_s_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .L_init_s_vec
.L_init_s_scalar:
    cmpq    %r12, %rax
    jae     .L_init_q
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    jmp     .L_init_s_scalar

.L_init_q:
    # Initialize q[0..n-1] to 0.0
    testq   %r13, %r13
    jle     .L_outer_loop_start
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_init_q_vec:
    cmpq    %r13, %rax
    jae     .L_init_q_scalar
    vmovupd %ymm0, (%rbp,%rax,8)
    addq    $4, %rax
    jmp     .L_init_q_vec
.L_init_q_scalar:
    cmpq    %r13, %rax
    jae     .L_outer_loop_start
    vmovsd  %xmm0, (%rbp,%rax,8)
    incq    %rax
    jmp     .L_init_q_scalar

.L_outer_loop_start:
    # Outer loop over i = 0 .. n-1
    xorq    %rax, %rax                # rax = i (row index)
.L_outer_loop:
    cmpq    %r13, %rax
    jae     .L_done

    # Load r[i] (scalar)
    vmovsd  (%rdi,%rax,8), %xmm3      # xmm3 = r[i]
    # Load p[i] (scalar)
    vmovsd  (%rbx,%rax,8), %xmm4      # xmm4 = p[i]

    # Base pointer for row i of A: A + i * m * 8
    leaq    (%r14,%rax,8), %rsi       # rsi = A + i*8 (bytes)
    imulq   %r12, %rsi                # rsi = A + i*m*8 (bytes). r12=m.
    # rsi now points to A[i*m]

    # Pointers for s and p
    movq    %r15, %r8                 # r8 = s
    movq    %rbx, %r9                 # r9 = p

    # Broadcast r[i] to ymm3
    vbroadcastsd %xmm3, %ymm3
    # Broadcast p[i] to ymm4
    vbroadcastsd %xmm4, %ymm4

    # Accumulator for q[i] (vector reduction)
    vxorpd  %ymm5, %ymm5, %ymm5       # ymm5 = partial sums for q[i]

    xorq    %rcx, %rcx                # rcx = j (column index)

.L_inner_loop:
    cmpq    %r12, %rcx
    jae     .L_inner_loop_scalar

    # Vector body (4 doubles)
    # Load A[i*m + j] (4 doubles)
    vmovupd (%rsi,%rcx,8), %ymm0      # ymm0 = A_row[j:j+3]

    # s[j:j+3] += A_row[j:j+3] * r[i]
    # vfmadd231pd src1, src2/mem, src3 -> src3 = src3 * src1 + src2/mem
    # We want: ymm0 * ymm3 + s_mem -> s_mem
    # Use ymm0 as src3 (acc), ymm3 as src1 (r), s_mem as src2.
    vfmadd231pd %ymm3, (%r8,%rcx,8), %ymm0  # ymm0 = ymm0*ymm3 + s[j:j+3]
    vmovupd %ymm0, (%r8,%rcx,8)             # store s

    # q_accum += A_row[j:j+3] * p[j:j+3]
    # Need original A_row. Reload it.
    vmovupd (%rsi,%rcx,8), %ymm0      # Reload A_row
    vfmadd231pd (%r9,%rcx,8), %ymm0, %ymm5 # ymm5 += p[j:j+3] * A_row

    addq    $4, %rcx
    jmp     .L_inner_loop

.L_inner_loop_scalar:
    # Scalar cleanup for remaining j (m % 4 != 0)
    cmpq    %r12, %rcx
    jae     .L_reduce_q
    vmovsd  (%rsi,%rcx,8), %xmm0      # A_ij
    vmovsd  (%r8,%rcx,8), %xmm1       # s_j
    vmulsd  %xmm3, %xmm0, %xmm0       # A_ij * r_i
    vaddsd  %xmm1, %xmm0, %xmm0       # + s_j
    vmovsd  %xmm0, (%r8,%rcx,8)       # store s_j

    vmovsd  (%rsi,%rcx,8), %xmm0      # Reload A_ij
    vfmadd231sd (%r9,%rcx,8), %xmm0, %xmm5 # xmm5[0] += A_ij * p_j

    incq    %rcx
    jmp     .L_inner_loop_scalar

.L_reduce_q:
    # Reduce ymm5 (4 partial sums) -> q[i]
    vextractf128 $1, %ymm5, %xmm6     # xmm6 = high 128 bits
    vaddpd  %xmm6, %xmm5, %xmm5       # xmm5 = low + high
    vhaddpd %xmm5, %xmm5, %xmm5       # xmm5 = [0]+[1], [2]+[3]
    vhaddpd %xmm5, %xmm5, %xmm5       # xmm5 = [sum, ...]
    vmovsd  %xmm5, (%rbp,%rax,8)      # store q[i]

    incq    %rax
    jmp     .L_outer_loop

.L_done:
    # Epilogue: Restore callee-saved registers
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   bicg, .-bicg
