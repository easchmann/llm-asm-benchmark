.text
.globl gemm
.type gemm, @function

gemm:
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    subq $16, %rsp

    # Save arguments to callee-saved registers
    movq %rdi, %r14         # r14 = ni
    movq %rsi, %r15         # r15 = nj
    movq %rdx, %r11         # r11 = nk
    movq %rcx, %r12         # r12 = C
    movq %r8, %r13          # r13 = A
    movq %r9, %r10          # r10 = B

    # Store alpha (xmm0) and beta (xmm1) on stack for broadcasting
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm2       # ymm2 = alpha (broadcast)
    vbroadcastsd 8(%rsp), %ymm3      # ymm3 = beta (broadcast)

    # i = 0
    xorq %rax, %rax
.Li_loop:
    # rdi = &A[i][0] = A + i * nk * 8
    movq %rax, %rsi
    imulq %r11, %rsi
    leaq (%r13, %rsi, 8), %rdi

    # r8 = &C[i][0] = C + i * nj * 8
    movq %rax, %rsi
    imulq %r15, %rsi
    leaq (%r12, %rsi, 8), %r8

    # j_block = 0
    xorq %rsi, %rsi
.Lj_loop:
    # Check if at least 4 elements remain in this row
    movq %r15, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jb .Lj_scalar

    # Vectorized: process 4 columns at once
    vpxor %ymm0, %ymm0, %ymm0         # accumulator = 0

    movq %rdi, %rcx                    # rcx = &A[i][0]
    leaq (%r10, %rsi, 8), %r9          # r9 = &B[0][rsi]

    movq %r11, %rdx
.Lk_loop:
    vbroadcastsd (%rcx), %ymm4       # ymm4 = A[i][k] (broadcast to 4 lanes)
    vmulpd (%r9), %ymm4, %ymm5        # ymm5 = B[k][j..j+3] * A[i][k]
    vaddpd %ymm0, %ymm5, %ymm0        # accumulate

    addq $8, %rcx                     # A pointer advance
    leaq (%r9, %r15, 8), %r9          # B pointer advance by nj*8

    decq %rdx
    jnz .Lk_loop

    # C[i][j..j+3] = alpha * acc + beta * C[i][j..j+3]
    vmulpd %ymm2, %ymm0, %ymm5        # ymm5 = alpha * acc
    vmovupd (%r8, %rsi, 8), %ymm4     # ymm4 = C[i][j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4        # ymm4 = beta * C
    vaddpd %ymm5, %ymm4, %ymm5        # ymm5 = alpha*acc + beta*C
    vmovupd %ymm5, (%r8, %rsi, 8)     # store result

    addq $4, %rsi
    jmp .Lj_loop

.Lj_scalar:
    # Handle remaining columns (0 to 3) with scalar SSE
    cmpq %r15, %rsi
    je .Lj_done
.Lj_scalar_loop:
    xorpd %xmm4, %xmm4               # scalar accumulator = 0

    movq %rdi, %rcx                   # rcx = &A[i][0]
    leaq (%r10, %rsi, 8), %r9         # r9 = &B[0][rsi]

    movq %r11, %rdx
.Lk_scalar:
    movsd (%r9), %xmm5
    mulsd (%rcx), %xmm5
    addsd %xmm5, %xmm4
    addq $8, %rcx
    leaq (%r9, %r15, 8), %r9
    decq %rdx
    jnz .Lk_scalar

    # C[i][rsi] = alpha * acc + beta * C[i][rsi]
    # Use stack copies since xmm0/xmm1 may have been clobbered
    movsd (%rsp), %xmm5               # xmm5 = alpha
    mulsd %xmm5, %xmm4                # xmm4 = alpha * acc
    movsd (%r8, %rsi, 8), %xmm5       # xmm5 = C[i][rsi]
    movsd 8(%rsp), %xmm6              # xmm6 = beta
    mulsd %xmm6, %xmm5                # xmm5 = beta * C[i][rsi]
    addsd %xmm5, %xmm4                # xmm4 = alpha*acc + beta*C
    movsd %xmm4, (%r8, %rsi, 8)

    addq $1, %rsi
    cmpq %r15, %rsi
    jb .Lj_scalar_loop

.Lj_done:
    incq %rax
    cmpq %r14, %rax
    jb .Li_loop

    # Epilogue
    addq $16, %rsp
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

.size gemm, .-gemm
