    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # s
    movq %r8, %r15           # q
    movq %r9, %r8            # p

    # ============ Part 1: Compute q = A * p (length n) ============
    # for i in 0..n-1:
    #   row_ptr = A + i*m*8
    #   acc = 0
    #   for j in 0..m-1: acc += row_ptr[j] * p[j]
    #   q[i] = acc

    xorq %r9, %r9            # i = 0
.Lq_outer:
    cmpq %r12, %r9
    jge .Lq_done

    # row_ptr = A + i*m*8
    movq %r13, %rax
    movq %r9, %rcx
    imulq %rbx, %rcx
    shlq $3, %rcx
    addq %rcx, %rax          # rax = &A[i][0]

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %rdi, %rdi          # j = 0
    movq %rbx, %rsi
    subq $4, %rsi            # m-4

    cmpq %rsi, %rdi
    jg .Lq_scalar_start

.Lq_vec_loop:
    cmpq %rsi, %rdi
    jg .Lq_scalar_start

    vmovupd (%rax,%rdi,8), %ymm4
    vmovupd (%r8,%rdi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    vmovupd 32(%rax,%rdi,8), %ymm4
    vmovupd 32(%r8,%rdi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1

    vmovupd 64(%rax,%rdi,8), %ymm4
    vmovupd 64(%r8,%rdi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    vmovupd 96(%rax,%rdi,8), %ymm4
    vmovupd 96(%r8,%rdi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm3, %ymm3

    addq $16, %rdi
    jmp .Lq_vec_loop

.Lq_scalar_start:
    # j in rdi, maybe already > m-4
    cmpq %rbx, %rdi
    jge .Lq_sum

.Lq_scalar_loop:
    vmovsd (%rax,%rdi,8), %xmm4
    vmovsd (%r8,%rdi,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm6
    vaddsd %xmm6, %xmm0, %xmm0
    incq %rdi
    cmpq %rbx, %rdi
    jl .Lq_scalar_loop

.Lq_sum:
    # Combine the four accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd %xmm0, (%r15,%r9,8)   # q[i] = sum

    incq %r9
    jmp .Lq_outer
.Lq_done:

    # ============ Part 2: Compute s = A^T * r (length m) ============
    # r is at rbp+16 (since we pushed 6 regs, original stack: ret, m, n, A, s, q, p, r)
    # Actually we pushed rbp, rbx, r12, r13, r14, r15 → that's 6 pushes + rbp.
    # After mov rsp,rbp, rbp+8 = return address, rbp+16 = m, rbp+24 = n, ...
    # So r pointer is at rbp + 16 + 7*8 = rbp+72? Let's count:
    # original args: 0:ret, 8:m, 16:n, 24:A, 32:s, 40:q, 48:p, 56:r
    # After push rbp: rbp+8 = old ret, rbp+16 = m, ... rbp+64 = r
    # So yes, r is at rbp+64.
    movq 64(%rbp), %rcx      # r

    # s pointer in r14
    # m in rbx, n in r12, A in r13

    # vector part : columns j=0..m-1 step 4
    xorq %rdx, %rdx          # j = 0
    movq %rbx, %rsi
    subq $4, %rsi            # m-4

    # if m < 4 skip to scalar
    cmpq %rsi, %rdx
    jg .Ls_scalar_start

.Ls_vec_outer:
    # acc0..acc3 = 0 (use ymm0..ymm3)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %r8, %r8            # i = 0

.Ls_vec_inner:
    cmpq %r12, %r8
    jge .Ls_vec_store

    # base = A + i*m*8
    movq %r13, %rdi
    movq %r8, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdi          # rdi = &A[i][0]

    # load 4 doubles from A[i][j..j+3]
    vmovupd (%rdi,%rdx,8), %ymm4

    # load r[i] and broadcast
    vmovsd (%rcx,%r8,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # acc += A * r[i]
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    # unroll a bit: also load next row if i+1 < n? Let's do one row per iter for simplicity.
    incq %r8
    jmp .Ls_vec_inner

.Ls_vec_store:
    # store acc0..acc3 to s[j..j+3]
    vmovupd %ymm0, (%r14,%rdx,8)

    addq $4, %rdx
    cmpq %rsi, %rdx
    jle .Ls_vec_outer
    jmp .Ls_scalar_start

.Ls_scalar_start:
    # scalar tail for remaining columns
.Ls_scalar_outer:
    cmpq %rbx, %rdx
    jge .Ls_done

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %r8, %r8            # i = 0

.Ls_scalar_inner:
    cmpq %r12, %r8
    jge .Ls_scalar_store

    # A[i*m + j]
    movq %r13, %rdi
    movq %r8, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdi
    vmovsd (%rdi,%rdx,8), %xmm1

    # r[i]
    vmovsd (%rcx,%r8,8), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r8
    jmp .Ls_scalar_inner

.Ls_scalar_store:
    vmovsd %xmm0, (%r14,%rdx,8)
    incq %rdx
    jmp .Ls_scalar_outer

.Ls_done:

    # restore
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
