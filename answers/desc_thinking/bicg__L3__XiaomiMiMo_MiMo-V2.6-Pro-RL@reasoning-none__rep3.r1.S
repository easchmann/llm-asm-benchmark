    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments:
    # rdi = m, rsi = n
    # rdx = A, rcx = s, r8 = q, r9 = p
    # stack(8) = r
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Load r from stack
    movq 40(%rsp), %r10            # r10 = r

    # Save s in rbx (callee-saved, but we pushed the original)
    movq %rcx, %rbx                # rbx = s base

    # --- Zero out s (m elements) ---
    movq %rdi, %rcx                # rcx = m (counter)
    movq %rbx, %r12                # r12 = cursor = s
    
    vpxor %ymm15, %ymm15, %ymm15   # zero vector

.Ls_zero_loop_256:
    cmpq $4, %rcx
    jl .Ls_zero_tail
    vmovupd %ymm15, (%r12)
    addq $32, %r12
    subq $4, %rcx
    jmp .Ls_zero_loop_256

.Ls_zero_tail:
    cmpq $2, %rcx
    jl .Ls_zero_tail_1
    movq $0, (%r12)
    movq $0, 8(%r12)
    addq $16, %r12
    subq $2, %rcx
.Ls_zero_tail_1:
    cmpq $1, %rcx
    jl .Ls_zero_done
    movq $0, (%r12)

.Ls_zero_done:
    # --- Main Loop ---
    movq $0, %rax                  # i = 0
.Lloop_i:
    # Compute row base of A[i, 0]
    movq %rax, %r12                # r12 = i
    imulq %rdi, %r12               # r12 = i * m
    leaq (%rdx, %r12, 8), %r12     # r12 = &A[i, 0]

    # =====================================
    # Compute q[i] = sum(A[i, j] * p[j])
    # =====================================
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator
    movq %rdi, %rcx                # counter = m
    movq %r9, %r13                 # cursor_p = p
    movq %r12, %r14                # cursor_A = &A[i, 0]

    # Process 4 doubles at a time
.Lq_loop_256:
    cmpq $4, %rcx
    jl .Lq_tail
    vmovupd (%r14), %ymm2          # A_vals
    vmovupd (%r13), %ymm3          # p_vals
    vmulpd %ymm2, %ymm3, %ymm2     # A * p
    vaddpd %ymm2, %ymm0, %ymm0     # acc += A * p
    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    jmp .Lq_loop_256

.Lq_tail:
.Lq_tail_loop:
    testq %rcx, %rcx
    jle .Lq_redux
    vmovsd (%r14), %xmm2
    vmovsd (%r13), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0     # adds to xmm0[0]
    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jmp .Lq_tail_loop

.Lq_redux:
    # Horiz sum ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm4  # top 2 lanes
    vaddpd %xmm4, %xmm0, %xmm4     # sum pairs
    vpermilps $0x4E, %xmm4, %xmm4  # swap high/low halves
    vaddsd %xmm4, %xmm4, %xmm0     # total in xmm0[0]

    vmovsd %xmm0, (%r8, %rax, 8)   # Store q[i]

    # =====================================
    # Update s: s[j] += A[i, j] * r[i]
    # =====================================
    vmovsd (%r10, %rax, 8), %xmm1  # xmm1 = r[i]

    movq %r12, %r14                # r14 = &A[i, 0]
    movq %rbx, %r13                # r13 = s (base)
    movq %rdi, %rcx                # counter = m

    # Broadcast r[i]
    vmovddup %xmm1, %ymm5

.Ls_loop_256:
    cmpq $4, %rcx
    jl .Ls_tail
    vmovupd (%r14), %ymm2          # A_vals
    vmulpd %ymm2, %ymm5, %ymm3     # A * r[i]
    vmovupd (%r13), %ymm4          # s_vals
    vaddpd %ymm4, %ymm3, %ymm6     # s += A * r[i]
    vmovupd %ymm6, (%r13)          # store s

    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    jmp .Ls_loop_256

.Ls_tail:
    testq %rcx, %rcx
    jle .Ls_done

.Ls_tail_loop:
    vmovsd (%r14), %xmm2           # A_val
    vmulsd %xmm2, %xmm1, %xmm3     # A * r[i]
    vmovsd (%r13), %xmm4           # s_val
    vaddsd %xmm4, %xmm3, %xmm5     # sum
    vmovsd %xmm5, (%r13)           # store

    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jmp .Ls_tail_loop

.Ls_done:
    incq %rax
    cmpq %rsi, %rax                # i < n?
    jl .Lloop_i

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
    .size bicg, .-bicg
