    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to stack to free up registers
    pushq %rdi          # n at -8(%rbp)
    pushq %rcx          # y_1 at -16(%rbp)
    pushq %r8           # y_2 at -24(%rbp)
    pushq %r9           # A   at -32(%rbp)

    # Register mapping for Loop 1
    movq %rsi, %r13     # r13 = x1 (cursor)
    movq %rdx, %r14     # r14 = x2 (base)
    
    # ---------------------------------------------
    # Loop 1: x1 = x1 + A * y_1
    # ---------------------------------------------
    movq -32(%rbp), %rbx        # rbx = A cursor
    movq -16(%rbp), %r15        # r15 = y_1 (base)

.L_loop1:
    testq %rdi, %rdi
    jz .L_end1

    # y_1 cursor resets for each row
    movq %r15, %r9

    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    movq %rdi, %r10             # r10 = inner counter (n)

.L_inner1:
    cmpq $16, %r10
    jb .L_inner1_8

    vmovupd (%rbx), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rbx), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rbx), %ymm4
    vmovupd 64(%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rbx), %ymm4
    vmovupd 96(%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    subq $16, %r10
    addq $128, %rbx
    addq $128, %r9
    jmp .L_inner1

.L_inner1_8:
    cmpq $8, %r10
    jb .L_inner1_4

    vmovupd (%rbx), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rbx), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    subq $8, %r10
    addq $64, %rbx
    addq $64, %r9

.L_inner1_4:
    cmpq $4, %r10
    jb .L_inner1_1

    vmovupd (%rbx), %xmm4
    vmovupd (%r9), %xmm5
    vmulpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0

    subq $4, %r10
    addq $32, %rbx
    addq $32, %r9

.L_inner1_1:
    testq %r10, %r10
    jz .L_inner1_reduce

    vmovsd (%rbx), %xmm4
    vmovsd (%r9), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    decq %r10
    addq $8, %rbx
    addq $8, %r9
    jmp .L_inner1_1

.L_inner1_reduce:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %ymm1, %ymm1
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm7, %ymm3, %xmm3

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vpermilpd $1, %xmm0, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    # Add to x1[i]
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Update pointers for next step in Loop 1 (next row)
    addq $8, %r13       # x1++

    decq %rdi
    jmp .L_loop1

.L_end1:
    # ---------------------------------------------
    # Loop 2: x2 = x2 + Transpose(A) * y_2
    # ---------------------------------------------
    
    # Restore arguments
    movq -32(%rbp), %rbx        # rbx = A base
    movq -8(%rbp), %rdi         # rdi = n (outer counter = number of columns)
    movq -24(%rbp), %r15        # r15 = y_2 base
    movq %r14, %r13             # r13 = x2 cursor
    movq %rdi, %rsi             # rsi = n (used for stride)
    shlq $3, %rsi               # rsi = n*8 = row stride in bytes

.L_loop2:
    testq %rdi, %rdi
    jz .L_exit

    # We are processing column j.
    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop counter = n (number of rows)
    movq %rdi, %r10             # r10 = n
    movq %r15, %r9              # r9 = y_2 cursor
    movq %rbx, %r8              # r8 = A column cursor

.L_inner2_scalar:
    testq %r10, %r10
    jz .L_inner2_reduce

    vmovsd (%r8), %xmm2
    vmovsd (%r9), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %rsi, %r8          # A += n*8
    addq $8, %r9            # y_2++
    decq %r10
    jmp .L_inner2_scalar

.L_inner2_reduce:
    # Accumulate to x2[j]
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Next column j+1
    addq $8, %r13           # x2++
    addq $8, %rbx           # Column j+1 starts at 8 bytes later than column j.

    decq %rdi
    jmp .L_loop2

.L_exit:
    vzeroupper
    leaq -40(%rbp), %rsp   # Restore stack pointer to before pushes (pop 8 + 32 = 40 bytes)
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
