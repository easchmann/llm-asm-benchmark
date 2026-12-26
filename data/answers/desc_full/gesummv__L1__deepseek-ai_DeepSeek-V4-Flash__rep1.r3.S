I see the issue - I was using `vmulsd` which multiplies only the lower 64 bits, but I had broadcast `alpha` and `beta` to all 128-bit lanes in `xmm0` and `xmm1`. The scalar operations need to use the lower double only. Also, I need to fix the reduction logic - my broadcast and accumulation was wrong because I was broadcasting each scalar value to 4 lanes and adding them all together, which is incorrect for a dot product.

Let me rewrite this properly with correct SIMD vectorization for the inner loop, handling multiple elements at once:

```asm
    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack to 16 bytes

    # Register mapping:
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp

    # Broadcast alpha and beta into ymm registers for scalar use
    vmovq %xmm0, %xmm0       # ensure only lower 64 bits used
    vmovq %xmm1, %xmm1

    xorq %r10, %r10          # i = 0

.Lrow_loop:
    cmpq %r12, %r10
    jge .Ldone

    # Compute row pointers for A and B
    movq %r10, %rax
    imulq %r12, %rax          # i*n
    leaq (%r13,%rax,8), %rcx  # A + i*n*8  (row i pointer)
    leaq (%r14,%rax,8), %rdx  # B + i*n*8

    # Initialize accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # sum_tmp = 0
    vxorpd %ymm3, %ymm3, %ymm3   # sum_y   = 0

    xorq %r11, %r11              # j = 0

    # Process 4 elements at a time with AVX
    movq %r12, %rax
    andq $-4, %rax               # rax = n & ~3

.Linner_loop_vec:
    cmpq %rax, %r11
    jge .Linner_loop_scalar

    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4   # x[j..j+3]

    # Load A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5  # A[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm6    # A*x
    vaddpd %ymm6, %ymm2, %ymm2    # sum_tmp +=

    # Load B[i][j..j+3]
    vmovupd (%rdx,%r11,8), %ymm7  # B[i][j..j+3]
    vmulpd %ymm4, %ymm7, %ymm8    # B*x
    vaddpd %ymm8, %ymm3, %ymm3    # sum_y +=

    addq $4, %r11
    jmp .Linner_loop_vec

.Linner_loop_scalar:
    cmpq %r12, %r11
    jge .Lend_inner

    # Load x[j]
    movsd (%r8,%r11,8), %xmm4    # x[j]

    # Load A[i][j]
    movsd (%rcx,%r11,8), %xmm5   # A[i][j]
    mulsd %xmm4, %xmm5           # A[i][j]*x[j]
    vaddsd %xmm5, %xmm2, %xmm2   # sum_tmp +=

    # Load B[i][j]
    movsd (%rdx,%r11,8), %xmm6   # B[i][j]
    mulsd %xmm4, %xmm6           # B[i][j]*x[j]
    vaddsd %xmm6, %xmm3, %xmm3   # sum_y +=

    incq %r11
    jmp .Linner_loop_scalar

.Lend_inner:
    # Reduce ymm2 to scalar (sum_tmp)
    vextractf128 $1, %ymm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2
    vmovddup %xmm2, %xmm6
    vaddpd %xmm6, %xmm2, %xmm2   # lower double holds sum_tmp
    vmovq %xmm2, %xmm2           # clear upper bits

    # Reduce ymm3 to scalar (sum_y)
    vextractf128 $1, %ymm3, %xmm6
    vaddpd %xmm6, %xmm3, %xmm3
    vmovddup %xmm3, %xmm6
    vaddpd %xmm6, %xmm3, %xmm3   # lower double holds sum_y
    vmovq %xmm3, %xmm3           # clear upper bits

    # tmp[i] = sum_tmp
    movsd %xmm2, (%r15,%r10,8)

    # y[i] = alpha * tmp[i] + beta * sum_y
    vmovsd (%r15,%r10,8), %xmm4  # tmp[i]
    vmulsd %xmm4, %xmm0, %xmm5   # alpha * tmp[i]
    vmulsd %xmm3, %xmm1, %xmm6   # beta * sum_y
    vaddsd %xmm5, %xmm6, %xmm7   # result
    movsd %xmm7, (%r9,%r10,8)

    incq %r10
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
    .size gesummv, .-gesummv
