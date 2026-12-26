.globl gemm
.type gemm, @function
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp               # align stack to 16 bytes

    # Preserve alpha and beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # Compute strides
    movq %rdx, %r11             # r11 = nk
    shlq $3, %r11               # r11 = nk*8 (A row stride)
    movq %rsi, %rax             # rax = nj
    shlq $3, %rax               # rax = nj*8 (C/B row stride)

    # Initialize loop counters
    xorl %ebx, %ebx             # i = 0

.Li_loop:
    cmpq %rdi, %rbx             # i < ni?
    jge .Ldone

    # Compute A row pointer: r13 = A + i*nk*8
    movq %r8, %r13
    movq %rbx, %r10
    imulq %r11, %r10
    addq %r10, %r13             # r13 = A + i*nk*8

    # Compute C row pointer: r12 = C + i*nj*8
    movq %rcx, %r12
    movq %rbx, %r10
    imulq %rax, %r10
    addq %r10, %r12             # r12 = C + i*nj*8

    # j loop (vector part): j = 0 while j+3 < nj (i.e., j < nj-3)
    xorl %ebp, %ebp             # j = 0
    movq %rsi, %r15             # r15 = nj
    subq $3, %r15               # nj-3

.Lj_vector:
    cmpq %r15, %rbp             # j >= nj-3? then less than 4 columns left
    jge .Lj_scalar_start

    # Initialize vector accumulator ymm0 = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorl %r10d, %r10d           # k = 0
    # B row pointer for k=0: r14 = B + 0*nj*8 + j*8
    movq %r9, %r14
    movq %rbp, %r11
    shlq $3, %r11               # j*8
    addq %r11, %r14             # r14 = B + j*8

.Lk_vector:
    cmpq %rdx, %r10             # k < nk?
    jge .Lk_done

    # Load A(i,k) scalar, broadcast to ymm1
    vmovsd (%r13,%r10,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B(k, j..j+3) vector
    vmovupd (%r14), %ymm2

    # ymm0 += A * B
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Increment k, advance B row pointer by nj*8
    incq %r10
    addq %rax, %r14             # r14 += nj*8
    jmp .Lk_vector

.Lk_done:
    # Multiply accumulator by alpha
    vbroadcastsd %xmm8, %ymm1   # broadcast alpha
    vmulpd %ymm1, %ymm0, %ymm0

    # Load C(i, j..j+3), multiply by beta, add, store
    vmovupd (%r12,%rbp,8), %ymm3
    vbroadcastsd %xmm9, %ymm4   # broadcast beta
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rbp,8)

    # j += 4
    addq $4, %rbp
    jmp .Lj_vector

.Lj_scalar_start:
    # scalar remainder loop for j from current to nj-1
    cmpq %rsi, %rbp             # j < nj?
    jge .Lnext_i

.Lj_scalar:
    # Compute dot product for C(i,j)
    vxorpd %xmm0, %xmm0, %xmm0  # acc = 0.0
    xorl %r10d, %r10d           # k = 0
    # B row pointer for k=0: r14 = B + 0*nj*8 + j*8
    movq %r9, %r14
    movq %rbp, %r11
    shlq $3, %r11
    addq %r11, %r14

.Lk_scalar:
    cmpq %rdx, %r10             # k < nk?
    jge .Lk_scalar_done

    vmovsd (%r13,%r10,8), %xmm1 # A(i,k)
    vmovsd (%r14), %xmm2        # B(k,j)
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0  # acc += A*B

    incq %r10
    addq %rax, %r14             # r14 += nj*8
    jmp .Lk_scalar

.Lk_scalar_done:
    # acc = alpha*acc + beta*C(i,j)
    vmulsd %xmm8, %xmm0, %xmm0
    vmovsd (%r12,%rbp,8), %xmm1 # C(i,j)
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rbp,8) # store back

    incq %rbp
    cmpq %rsi, %rbp
    jl .Lj_scalar

.Lnext_i:
    # i += 1
    incq %rbx
    jmp .Li_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gemm, .-gemm
