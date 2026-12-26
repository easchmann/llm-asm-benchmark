.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment (System V AMD64 ABI)
    # RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    movq %rdi, %rbx          # RBX = n
    movq %rcx, %r12          # R12 = y_1
    movq %r8, %r13           # R13 = y_2
    movq %rsi, %r14          # R14 = x1
    movq %rdx, %r15          # R15 = x2
    # R9 = A (matrix base) -- keep in R9 for the whole function

    # Precompute row_stride = n * 8
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %rbp          # RBP = row_stride

    # vector_count = n / 4, remainder = n % 4
    movq %rbx, %r10
    shrq $2, %r10            # R10 = vector_count
    movq %rbx, %r11
    andq $3, %r11            # R11 = remainder (0..3)

    # ============================================================
    # Loop 1: x1 += A * y_1   (row-wise dot products)
    # ============================================================
    movq %rbx, %rcx          # outer loop counter = n
    movq %r9, %rsi           # RSI = current row of A
    movq %r14, %rdi          # RDI = current element of x1

.Louter1:
    # Zero vector accumulator (YMM0) and scalar accumulator (XMM4)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm4, %xmm4, %xmm4

    # Set up pointers for inner loop (used by both vector and scalar parts)
    movq %r12, %rax          # RAX = pointer into y_1 (start of y_1)
    movq %rsi, %rdx          # RDX = pointer into current row of A (start of row)

    # --- Vectorized inner loop (4 doubles per iteration) ---
    testq %r10, %r10
    jz .Lscalar1

    movq %r10, %r8           # R8 = vector loop counter

.Lvec1:
    vmovupd (%rdx), %ymm1    # load 4 doubles from A
    vmovupd (%rax), %ymm2    # load 4 doubles from y_1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rdx
    addq $32, %rax
    decq %r8
    jnz .Lvec1

    # --- Scalar remainder loop ---
.Lscalar1:
    testq %r11, %r11
    jz .Lhsum1

    movq %r11, %r8           # R8 = remainder counter
    # RDX and RAX already point to the remainder elements

.Lscalar_loop1:
    vmovsd (%rdx), %xmm5
    vmovsd (%rax), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    addq $8, %rdx
    addq $8, %rax
    decq %r8
    jnz .Lscalar_loop1

    # --- Horizontal sum of YMM0 (4 doubles) into XMM0 ---
.Lhsum1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # XMM0[0] = sum of 4 lanes

    # Add scalar remainder
    vaddsd %xmm4, %xmm0, %xmm0

    # Update x1[i] = x1[i] + dot_product
    vmovsd (%rdi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)

    # Advance to next row
    addq %rbp, %rsi          # RSI += row_stride
    addq $8, %rdi            # RDI += 8
    decq %rcx
    jnz .Louter1

    # ============================================================
    # Loop 2: x2 += A^T * y_2   (column-wise via row-wise outer product)
    # ============================================================
    movq %rbx, %rcx          # outer loop counter = n
    movq %r9, %rsi           # RSI = current row of A (starts at matrix base)
    movq %r13, %rdx          # RDX = current element of y_2

.Louter2:
    # Broadcast y_2[j] to all lanes of YMM1
    vmovsd (%rdx), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Set up pointers for inner loop (used by both vector and scalar parts)
    movq %r15, %r8           # R8 = pointer into x2 (start of x2)
    movq %rsi, %r12          # R12 = pointer into current row of A (start of row)

    # --- Vectorized inner loop ---
    testq %r10, %r10
    jz .Lscalar2

    movq %r10, %r9           # R9 = vector loop counter (safe: matrix base no longer needed)

.Lvec2:
    vmovupd (%r8), %ymm0     # load 4 doubles from x2
    vmovupd (%r12), %ymm2    # load 4 doubles from A
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)     # store back to x2
    addq $32, %r8
    addq $32, %r12
    decq %r9
    jnz .Lvec2

    # --- Scalar remainder loop ---
.Lscalar2:
    testq %r11, %r11
    jz .Lnext_row2

    movq %r11, %r9           # R9 = remainder counter
    # R8 and R12 point to remainder elements

.Lscalar_loop2:
    vmovsd (%r8), %xmm0
    vmovsd (%r12), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2   # XMM1 holds y_2[j] in low lane
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    addq $8, %r8
    addq $8, %r12
    decq %r9
    jnz .Lscalar_loop2

.Lnext_row2:
    addq %rbp, %rsi          # next row of A
    addq $8, %rdx            # next element of y_2
    decq %rcx
    jnz .Louter2

    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mvt, .-mvt
