.globl gemver
.text

gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                # keep 16-byte alignment for xmm saves

    # Save arguments in callee-saved registers
    movq %rdi, %rbx              # n
    movq %rcx, %r12              # A
    movq %r8, %r13               # u1
    movq %r9, %r14               # v1
    movq 16(%rbp), %r10          # u2
    movq 24(%rbp), %r11          # v2
    movq 32(%rbp), %r15          # w
    movq 40(%rbp), %rdx          # x
    movq 48(%rbp), %rcx          # y
    movq 56(%rbp), %rax          # z

    # Save alpha/beta in xmm8/xmm9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Allocate stack for two temp arrays (each n*8 bytes)
    movq %rbx, %rax
    shlq $3, %rax                # n*8
    movq %rax, %r14              # keep size
    subq %rax, %rsp              # space for tmp1
    andq $-32, %rsp              # align to 32
    movq %rsp, %rdi              # tmp1 pointer
    subq %rax, %rsp              # space for tmp2
    andq $-32, %rsp
    movq %rsp, %rsi              # tmp2 pointer

    # ======= Phase 1: A += u1*v1^T + u2*v2^T =======
    xorq %r9, %r9                # i = 0
.outer_A:
    cmpq %rbx, %r9
    jge .end_outer_A

    # row address: A + i*n*8
    movq %r9, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r10              # row pointer

    # load u1[i] and u2[i]
    vmovsd (%r13,%r9,8), %xmm0
    vmovsd 16(%rbp), %rax
    vmovsd (%rax,%r9,8), %xmm1
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq %r8, %r8                # j = 0
.inner_A_vec:
    leaq 4(%r8), %rax
    cmpq %rax, %rbx
    jl .inner_A_rem

    # load v1[j..j+3] and v2[j..j+3]
    vmovupd (%r14,%r8,8), %ymm4
    vmovupd 24(%rbp), %rax
    vmovupd (%rax,%r8,8), %ymm5

    # contrib = u1i*v1 + u2i*v2
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm7, %ymm6, %ymm6

    # add to A[row+j]
    vmovupd (%r10,%r8,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r10,%r8,8)

    addq $4, %r8
    jmp .inner_A_vec

.inner_A_rem:
    cmpq %rbx, %r8
    jge .end_inner_A
    vmovsd (%r14,%r8,8), %xmm4
    vmovsd 24(%rbp), %rax
    vmovsd (%rax,%r8,8), %xmm5
    vmulpd %xmm2, %xmm4, %xmm6
    vmulpd %xmm3, %xmm5, %xmm7
    vaddpd %xmm7, %xmm6, %xmm6
    vmovsd (%r10,%r8,8), %xmm7
    vaddpd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%r10,%r8,8)
    incq %r8
    jmp .inner_A_rem

.end_inner_A:
    incq %r9
    jmp .outer_A
.end_outer_A:

    # ======= Phase 2: tmp = A^T * y, then x += beta*tmp + z =======
    xorq %r9, %r9                # j = 0
.outer_T:
    cmpq %rbx, %r9
    jge .end_outer_T

    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%r9,8)   # tmp[j] = 0

    xorq %r8, %r8                # i = 0
.inner_T:
    cmpq %rbx, %r8
    jge .end_inner_T

    # A[i*n + j]
    movq %r8, %rax
    imulq %rbx, %rax
    addq %r9, %rax
    shlq $3, %rax
    addq %r12, %rax
    vmovsd (%rax), %xmm0
    vmovsd (%rcx,%r8,8), %xmm1   # y[i]
    vmulsd %xmm0, %xmm1, %xmm0
    vmovsd (%rdi,%r9,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rdi,%r9,8)

    incq %r8
    jmp .inner_T
.end_inner_T:
    incq %r9
    jmp .outer_T
.end_outer_T:

    # x[j] = x[j] + beta*tmp[j] + z[j]
    xorq %r8, %r8                # j = 0
.update_x:
    cmpq %rbx, %r8
    jge .end_update_x

    vmovsd (%rdx,%r8,8), %xmm0   # x[j]
    vmovsd (%rdi,%r8,8), %xmm1   # tmp[j]
    vmulsd %xmm9, %xmm1, %xmm1   # beta*tmp[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rax,%r8,8), %xmm1   # z[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r8,8)

    incq %r8
    jmp .update_x
.end_update_x:

    # ======= Phase 3: w += alpha * A * x_new =======
    xorq %r9, %r9                # i = 0
.outer_W:
    cmpq %rbx, %r9
    jge .end_outer_W

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator

    # row address: A + i*n*8
    movq %r9, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r10              # row pointer

    xorq %r8, %r8                # j = 0
.inner_W_vec:
    leaq 4(%r8), %rax
    cmpq %rax, %rbx
    jl .inner_W_rem

    vmovupd (%r10,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2   # x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r8
    jmp .inner_W_vec

.inner_W_rem:
    cmpq %rbx, %r8
    jge .end_inner_W

    vmovsd (%r10,%r8,8), %xmm1
    vmovsd (%rdx,%r8,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r8
    jmp .inner_W_rem

.end_inner_W:
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # sum in low double

    # w[i] += alpha * sum
    vmovsd (%r15,%r9,8), %xmm1   # w[i]
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r9,8)

    incq %r9
    jmp .outer_W
.end_outer_W:

    # Cleanup
    leaq -40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
