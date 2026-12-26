.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12       # m
    movq %rsi, %r13       # n
    movq %rdx, %r14       # A
    movq %rcx, %r15       # x
    movq %r8,  %rbx       # y
    movq %r9,  %rbp       # tmp

    # Compute row stride in bytes: n * 8
    movq %r13, %r8
    shlq $3, %r8          # row_stride = n * 8

    # Zero y array (size n)
    vxorpd %ymm0, %ymm0, %ymm0   # zero vector
    movq %rbx, %r9               # r9 = pointer into y
    movq %r13, %rcx
    shrq $2, %rcx                # rcx = n / 4
    testq %rcx, %rcx
    jz .zero_scalar
.zero_vector:
    vmovupd %ymm0, (%r9)
    addq $32, %r9
    decq %rcx
    jnz .zero_vector
.zero_scalar:
    movq %r13, %rcx
    andq $3, %rcx                # rcx = n % 4
    testq %rcx, %rcx
    jz .outer_init
.zero_scalar_loop:
    vmovsd %xmm0, (%r9)
    addq $8, %r9
    decq %rcx
    jnz .zero_scalar_loop

.outer_init:
    xorq %rdi, %rdi              # i = 0
    movq %r14, %rsi              # row pointer = A

.outer_loop:
    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator = 0
    movq %rsi, %rdx              # rdx = current row element pointer
    movq %r15, %r9               # r9 = x pointer
    movq %r13, %rcx
    shrq $2, %rcx                # rcx = n / 4
    testq %rcx, %rcx
    jz .dot_scalar
.dot_vector:
    vmovupd (%rdx), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $32, %rdx
    addq $32, %r9
    decq %rcx
    jnz .dot_vector

.dot_scalar:
    # Horizontal reduction of ymm1 (4 doubles) -> xmm1 (low 64 bits = sum)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] now holds the sum

    movq %r13, %rcx
    andq $3, %rcx                # rcx = n % 4
    testq %rcx, %rcx
    jz .dot_store
.dot_scalar_loop:
    vmovsd (%rdx), %xmm3
    vmovsd (%r9), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    addq $8, %rdx
    addq $8, %r9
    decq %rcx
    jnz .dot_scalar_loop

.dot_store:
    vmovsd %xmm1, (%rbp, %rdi, 8)   # tmp[i] = dot product

    # Update y: y[j] += A[i][j] * tmp[i]
    vbroadcastsd %xmm1, %ymm2       # broadcast tmp[i] to all lanes of ymm2
    movq %rsi, %rdx                 # rdx = row pointer
    movq %rbx, %r9                  # r9 = y pointer
    movq %r13, %rcx
    shrq $2, %rcx                   # rcx = n / 4
    testq %rcx, %rcx
    jz .update_scalar
.update_vector:
    vmovupd (%rdx), %ymm3
    vmovupd (%r9), %ymm4
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    addq $32, %rdx
    addq $32, %r9
    decq %rcx
    jnz .update_vector

.update_scalar:
    movq %r13, %rcx
    andq $3, %rcx                   # rcx = n % 4
    testq %rcx, %rcx
    jz .next_row
.update_scalar_loop:
    vmovsd (%rdx), %xmm3
    vmovsd (%r9), %xmm4
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r9)
    addq $8, %rdx
    addq $8, %r9
    decq %rcx
    jnz .update_scalar_loop

.next_row:
    addq %r8, %rsi                  # advance to next row
    incq %rdi
    cmpq %r12, %rdi
    jne .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
