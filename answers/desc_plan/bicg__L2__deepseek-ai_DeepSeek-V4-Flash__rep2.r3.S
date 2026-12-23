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

    # Save arguments to callee-saved registers
    movq %rdi, %rbx          # m
    movq %rsi, %r12          # n
    movq %rdx, %r13          # A
    movq %rcx, %r14          # s
    movq %r8, %r15           # q
    movq %r9, %r8            # p

    # r is on the stack at 8(%rbp) + 6*8 = 64(%rbp) after pushes
    movq 64(%rbp), %r9       # r

    # ============ Part 1: Compute q = A * p (length n) ============
    xorq %r10, %r10          # i = 0
.Lq_outer:
    cmpq %r12, %r10
    jge .Lq_done

    # row_ptr = A + i*m*8
    movq %r13, %rax
    movq %r10, %rcx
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
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # The horizontal sum is in the low 64 bits of ymm0
    vmovsd %xmm0, (%r15,%r10,8)   # q[i] = sum

    incq %r10
    jmp .Lq_outer
.Lq_done:

    # ============ Part 2: Compute s = A^T * r (length m) ============
    # r is in r9 (loaded above)
    # s in r14, m in rbx, n in r12, A in r13

    # vector part: process 4 columns at a time
    xorq %rdx, %rdx          # j = 0
    movq %rbx, %rsi
    subq $4, %rsi            # m-4

    cmpq %rsi, %rdx
    jg .Ls_scalar_start

.Ls_vec_outer:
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

    vmovupd (%rdi,%rdx,8), %ymm4

    vmovsd (%r9,%r8,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    incq %r8
    jmp .Ls_vec_inner

.Ls_vec_store:
    vmovupd %ymm0, (%r14,%rdx,8)

    addq $4, %rdx
    cmpq %rsi, %rdx
    jle .Ls_vec_outer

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

    movq %r13, %rdi
    movq %r8, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdi
    vmovsd (%rdi,%rdx,8), %xmm1

    vmovsd (%r9,%r8,8), %xmm2

    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %r8
    jmp .Ls_scalar_inner

.Ls_scalar_store:
    vmovsd %xmm0, (%r14,%rdx,8)
    incq %rdx
    jmp .Ls_scalar_outer

.Ls_done:

    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
