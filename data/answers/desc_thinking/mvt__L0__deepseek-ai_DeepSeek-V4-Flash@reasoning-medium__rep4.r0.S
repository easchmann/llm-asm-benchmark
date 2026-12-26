.text
.globl mvt
.type mvt, @function

mvt:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # n
    movq %rsi, %r13        # x1
    movq %rdx, %r14        # x2
    movq %rcx, %r15        # y1
    movq %r8, %rbx         # y2
    movq %r9, %rbp         # A

    # =================== x1 += A * y1 ===================
    xorq %r11, %r11        # i = 0
.L1_outer:
    cmp %r12, %r11
    jge .L1_done

    # compute row pointer: A + i*n*8
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rcx   # rcx = A + i*n*8

    vxorpd %ymm0, %ymm0, %ymm0    # vector accumulator (4 partial sums)
    vxorpd %xmm4, %xmm4, %xmm4    # scalar sum = 0

    xorq %r10, %r10        # j = 0

.L1_vec:
    leaq 4(%r10), %rdx
    cmp %r12, %rdx
    jg .L1_vec_end

    vmovupd (%rcx,%r10,8), %ymm1
    vmovupd (%r15,%r10,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %r10
    jmp .L1_vec

.L1_vec_end:
    # horizontal add ymm0 to single double in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4   # scalar sum += vector sum

    # scalar remainder loop
.L1_scalar:
    cmp %r12, %r10
    jge .L1_scalar_done
    vmovsd (%rcx,%r10,8), %xmm0
    vmulsd (%r15,%r10,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4
    incq %r10
    jmp .L1_scalar

.L1_scalar_done:
    # x1[i] += sum
    vmovsd (%r13,%r11,8), %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r11,8)

    incq %r11
    jmp .L1_outer
.L1_done:

    # =================== x2 += A^T * y2 ===================
    xorq %r11, %r11        # j = 0
.L2_outer:
    cmp %r12, %r11
    jge .L2_done

    # broadcast y2[j]
    vbroadcastsd (%rbx,%r11,8), %ymm4

    # compute row pointer: A + j*n*8
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rcx   # rcx = A + j*n*8

    xorq %r10, %r10        # i = 0

.L2_vec:
    leaq 4(%r10), %rdx
    cmp %r12, %rdx
    jg .L2_vec_end

    vmovupd (%rcx,%r10,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%r14,%r10,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)
    addq $4, %r10
    jmp .L2_vec

.L2_vec_end:
.L2_scalar:
    cmp %r12, %r10
    jge .L2_scalar_done
    vmovsd (%rcx,%r10,8), %xmm0
    vmulsd (%rbx,%r11,8), %xmm0, %xmm0
    vaddsd (%r14,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r10,8)
    incq %r10
    jmp .L2_scalar

.L2_scalar_done:
    incq %r11
    jmp .L2_outer
.L2_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mvt, .-mvt
