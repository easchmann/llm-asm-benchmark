.globl trmm
.text
trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    movsd %xmm0, -8(%rbp)         # store alpha

    movq %rdi, %r12               # m
    movq %rsi, %r13               # n
    movq %rcx, %r14               # A
    movq %r8,  %r15               # B

    xorq %rbx, %rbx               # i = 0
.L_outer:
    cmpq %r12, %rbx
    jge .L_done

    # r9 = i * n * 8
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq %rax, %r9

    xorq %rsi, %rsi               # j = 0

    # ---- Vectorized loop over columns (4 at a time) ----
.L_vec_loop:
    leaq 4(%rsi), %rax
    cmpq %r13, %rax
    jg .L_scalar_loop

    # acc = B[i][j..j+3]
    vmovupd (%r15,%r9,%rsi,8), %ymm0

    # k = i+1
    leaq 1(%rbx), %rcx
    cmpq %r12, %rcx
    jge .L_after_k_vec

.L_k_vec_loop:
    # a = A[k*m + i]
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    shlq $3, %rax
    vmovsd (%r14,%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # b = B[k][j..j+3]
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    vmovupd (%r15,%rax,%rsi,8), %ymm3

    # acc += a * b
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    incq %rcx
    cmpq %r12, %rcx
    jl .L_k_vec_loop

.L_after_k_vec:
    # acc *= alpha
    vmovsd -8(%rbp), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd %ymm4, %ymm0, %ymm0

    # B[i][j..j+3] = acc
    vmovupd %ymm0, (%r15,%r9,%rsi,8)

    addq $4, %rsi
    jmp .L_vec_loop

    # ---- Scalar remainder loop ----
.L_scalar_loop:
    cmpq %r13, %rsi
    jge .L_next_i

    movq %r15, %rax
    addq %r9, %rax                # rax = B + i*n

.L_scalar_inner:
    vmovsd (%rax,%rsi,8), %xmm0   # sum = B[i][j]

    leaq 1(%rbx), %rcx            # k = i+1
    cmpq %r12, %rcx
    jge .L_after_k_scalar

.L_k_scalar_loop:
    # a = A[k*m + i]
    movq %rcx, %rdx
    imulq %r12, %rdx
    addq %rbx, %rdx
    shlq $3, %rdx
    vmovsd (%r14,%rdx), %xmm1

    # b = B[k][j]
    movq %rcx, %rdx
    imulq %r13, %rdx
    shlq $3, %rdx
    vmovsd (%r15,%rdx,%rsi,8), %xmm2

    # sum += a * b
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rcx
    cmpq %r12, %rcx
    jl .L_k_scalar_loop

.L_after_k_scalar:
    # sum *= alpha
    vmovsd -8(%rbp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax,%rsi,8)

    incq %rsi
    cmpq %r13, %rsi
    jl .L_scalar_inner

.L_next_i:
    incq %rbx
    jmp .L_outer

.L_done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
