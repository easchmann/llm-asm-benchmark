    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register mapping
    movq %rdi, %r15          # r15 = n (outer counter loop1)
    movq %rsi, %r13          # r13 = x1 (cursor)
    movq %rdx, %r14          # r14 = x2 (base)
    movq %rcx, %r12          # r12 = y_1 (base)

    # Save n to stack (we need it for loop 2)
    # rdi will be used for counter, rdx for y_1 cursor
    movq %rdi, %rbx          # rbx = n (constant)

    movq %r8, %r11           # r11 = y_2 base (callee saved? no r11 is caller saved)
    # Actually we need to save y_2 and A safely. Use stack.
    pushq %r8                # y_2
    pushq %r9                # A

    # ---------------------------------------------
    # Loop 1: x1 = x1 + A * y_1
    # ---------------------------------------------
    movq -8(%rsp), %rdx      # A cursor = A initially
    movq %r12, %rcx          # y_1 cursor

.L_loop1:
    testq %r15, %r15
    jz .L_end1

    # y_1 cursor resets for each row
    movq %r12, %rcx          # rcx = y_1 cursor

    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    movq %rbx, %rdi          # rdi = inner counter (n)

    movq %rdx, %rsi          # rsi = A row cursor

.L_inner1:
    cmpq $16, %rdi
    jb .L_inner1_8

    vmovupd (%rsi), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    subq $16, %rdi
    addq $128, %rsi
    addq $128, %rcx
    jmp .L_inner1

.L_inner1_8:
    cmpq $8, %rdi
    jb .L_inner1_4

    vmovupd (%rsi), %ymm4
    vmovupd (%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rcx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    subq $8, %rdi
    addq $64, %rsi
    addq $64, %rcx

.L_inner1_4:
    cmpq $4, %rdi
    jb .L_inner1_1

    vmovupd (%rsi), %xmm4
    vmovupd (%rcx), %xmm5
    vmulpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0

    subq $4, %rdi
    addq $32, %rsi
    addq $32, %rcx

.L_inner1_1:
    testq %rdi, %rdi
    jz .L_inner1_reduce

    vmovsd (%rsi), %xmm4
    vmovsd (%rcx), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    decq %rdi
    addq $8, %rsi
    addq $8, %rcx
    jmp .L_inner1_1

.L_inner1_reduce:
    # Horizontal sum of ymm0, ymm1, ymm2, ymm3
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm7
    vaddpd %xmm7, %xmm3, %xmm3

    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    vpermilpd $1, %xmm0, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    # Add to x1[i]
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Update pointers for next step in Loop 1 (next row)
    addq $8, %r13       # x1++
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx
    addq %rbx, %rdx  # rdx += n*8

    decq %r15
    jmp .L_loop1

.L_end1:
    # ---------------------------------------------
    # Loop 2: x2 = x2 + Transpose(A) * y_2
    # ---------------------------------------------
    
    movq %rbx, %rdi          # rdi = n (outer counter = number of columns)
    movq %rbx, %rsi
    shlq $3, %rsi            # rsi = n*8 = row stride in bytes

    movq -8(%rsp), %rdx      # rdx = A base
    movq -16(%rsp), %rcx     # rcx = y_2 base
    movq %r14, %r13          # r13 = x2 cursor

.L_loop2:
    testq %rdi, %rdi
    jz .L_exit

    # We are processing column j.
    vxorpd %xmm0, %xmm0, %xmm0

    # Inner loop counter = n (number of rows)
    movq %rbx, %r10          # r10 = n
    movq %rcx, %r8           # r8 = y_2 cursor
    movq %rdx, %r9           # r9 = A column cursor

.L_inner2_scalar:
    testq %r10, %r10
    jz .L_inner2_reduce

    vmovsd (%r9), %xmm2
    vmovsd (%r8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq %rsi, %r9          # A += n*8
    addq $8, %r8            # y_2++
    decq %r10
    jmp .L_inner2_scalar

.L_inner2_reduce:
    # Accumulate to x2[j]
    vaddsd (%r13), %xmm0, %xmm0
    vmovsd %xmm0, (%r13)

    # Next column j+1
    addq $8, %r13           # x2++
    addq $8, %rdx           # Column j+1 starts at 8 bytes later than column j.

    decq %rdi
    jmp .L_loop2

.L_exit:
    popq %rcx   # trash
    popq %rcx   # trash
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
