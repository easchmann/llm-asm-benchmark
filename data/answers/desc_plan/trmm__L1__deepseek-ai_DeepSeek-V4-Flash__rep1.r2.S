    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A base
    movq %rcx, %r15        # B base

    # Precompute byte strides and store on stack
    # m*8 for row stride in A
    leaq (,%r12,8), %rax
    pushq %rax             # 0(%rsp) = m*8

    # n*8 for row stride in B
    leaq (,%r13,8), %rax
    pushq %rax             # 8(%rsp) = n*8

    # Outer loop over i (0 to m-1)
    xorq %rcx, %rcx        # i = 0
.Louter_loop:
    cmpq %r12, %rcx
    jge .Ldone

    # Compute B_row_i = B + i*n*8
    movq %rcx, %rax
    imulq 8(%rsp), %rax
    addq %r15, %rax        # rax = B_row_i

    # Keep B_row_i in r9 for the entire row processing
    movq %rax, %r9

    # Compute A_col_base = A + i*8
    leaq (%r14,%rcx,8), %r8

    # Vector loop over j, 4 columns at a time
    xorq %rsi, %rsi        # j = 0
.Lvec_j_loop:
    leaq 3(%rsi), %rax
    cmpq %r13, %rax
    jge .Ltail_j_loop

    # Load original B[i][j..j+3] into ymm0
    vmovupd (%r9,%rsi,8), %ymm0

    # Inner k loop
    leaq 1(%rcx), %rbx     # k = i+1
    cmpq %r12, %rbx
    jge .Lvec_after_k

.Lvec_k_loop:
    # addr_A = A_col_base + k*m*8
    movq %rbx, %rax
    imulq 0(%rsp), %rax
    addq %r8, %rax
    vbroadcastsd (%rax), %ymm1

    # addr_B = B + k*n*8 + j*8
    movq %rbx, %rax
    imulq 8(%rsp), %rax
    addq %r15, %rax
    leaq (%rax,%rsi,8), %rax

    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rbx
    cmpq %r12, %rbx
    jl .Lvec_k_loop

.Lvec_after_k:
    # Multiply by alpha (broadcast)
    vbroadcastsd %xmm0, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%r9,%rsi,8)

    addq $4, %rsi
    jmp .Lvec_j_loop

# Scalar tail
.Ltail_j_loop:
    cmpq %r13, %rsi
    jge .Lnext_i

    # sum = B[i][j]
    vmovsd (%r9,%rsi,8), %xmm2

    # Inner k loop
    leaq 1(%rcx), %rbx
    cmpq %r12, %rbx
    jge .Ltail_after_k

.Ltail_k_loop:
    # addr_A = A_col_base + k*m*8
    movq %rbx, %rax
    imulq 0(%rsp), %rax
    addq %r8, %rax
    vmovsd (%rax), %xmm1   # A[k][i]

    # addr_B = B + k*n*8 + j*8
    movq %rbx, %rax
    imulq 8(%rsp), %rax
    addq %r15, %rax
    leaq (%rax,%rsi,8), %rax

    vmovsd (%rax), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm2

    incq %rbx
    cmpq %r12, %rbx
    jl .Ltail_k_loop

.Ltail_after_k:
    # sum *= alpha
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rsi,8)

    incq %rsi
    jmp .Ltail_j_loop

.Lnext_i:
    incq %rcx
    jmp .Louter_loop

.Ldone:
    # Remove saved strides
    addq $16, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
