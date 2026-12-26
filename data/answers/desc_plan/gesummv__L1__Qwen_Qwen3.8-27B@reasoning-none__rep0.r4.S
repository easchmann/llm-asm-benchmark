    .globl gesummv
    .text

gesummv:
    # System V ABI:
    # %rdi = n
    # %xmm0 = alpha (scalar double)
    # %xmm1 = beta (scalar double)
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # %rsp+8 = x
    # %rsp+16 = y

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # Stack layout after 7 pushes:
    # rsp + 0:  rbx (saved)
    # rsp + 8:  r12 (saved)
    # rsp + 16: r13 (saved)
    # rsp + 24: r14 (saved)
    # rsp + 32: r15 (saved)
    # rsp + 40: r10 (saved)
    # rsp + 48: r11 (saved)
    # rsp + 56: return address
    # rsp + 64: x (7th arg)
    # rsp + 72: y (8th arg)

    movq 64(%rsp), %r13      # x
    movq 72(%rsp), %r14      # y
    movq %rcx, %r10          # A
    movq %r8, %r11           # B
    movq %r9, %r12           # tmp
    movq %rdi, %rbx          # n

    # Load alpha and beta into scalar registers
    movsd %xmm0, %xmm5      # alpha
    movsd %xmm1, %xmm6      # beta

    testq %rbx, %rbx
    jle .Ldone

    xorq %r15, %r15          # row index i = 0

.Louter:
    # Compute row offset in bytes: i * n * 8
    movq %rbx, %rax
    imulq %r15, %rax         # rax = i * n
    shlq $3, %rax            # rax = i * n * 8

    leaq (%r10,%rax), %rcx   # A[i][0]
    leaq (%r11,%rax), %rdx   # B[i][0]
    leaq (%r12,%rax), %r8    # tmp[i]
    leaq (%r14,%rax), %r9    # y[i]

    # Initialize accumulators to zero
    vpxor %ymm3, %ymm3, %ymm3
    vpxor %ymm4, %ymm4, %ymm4

    # Prepare inner loop pointers
    movq %rbx, %r15          # remaining columns j
    movq %r13, %rsi          # x pointer

    # Vector loop: process 4 doubles at a time
.Lvec_loop:
    cmpq $4, %r15
    jl .Lvec_end

    vmovupd (%rcx), %ymm0    # A[i][j..j+3]
    vmovupd (%rdx), %ymm1    # B[i][j..j+3]
    vmovupd (%rsi), %ymm2    # x[j..j+3]

    # tmp_acc += A[i][j..j+3] * x[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    # y_acc += B[i][j..j+3] * x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4

    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %r15
    jmp .Lvec_loop

.Lvec_end:
    # Scalar remainder loop
.Lscalar_loop:
    testq %r15, %r15
    jle .Lrow_done

    vmovsd (%rcx), %xmm0
    vmovsd (%rdx), %xmm1
    vmovsd (%rsi), %xmm2

    vmulsd %xmm0, %xmm2, %xmm7
    vaddsd %xmm7, %xmm3, %xmm3

    vmulsd %xmm1, %xmm2, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4

    addq $8, %rcx
    addq $8, %rdx
    addq $8, %rsi
    decq %r15
    jmp .Lscalar_loop

.Lrow_done:
    # Reduce ymm3 (4 doubles) to scalar sum in xmm3
    vextractf128 $1, %ymm3, %xmm7   # xmm7 = upper 128 bits of ymm3
    vaddpd %xmm7, %xmm3, %xmm3      # xmm3 = lower + upper
    haddpd %xmm3, %xmm3             # sum of all 4

    # Reduce ymm4 (4 doubles) to scalar sum in xmm4
    vextractf128 $1, %ymm4, %xmm7   # xmm7 = upper 128 bits of ymm4
    vaddpd %xmm7, %xmm4, %xmm4      # xmm4 = lower + upper
    haddpd %xmm4, %xmm4             # sum of all 4

    # Store tmp[i] = tmp_acc
    vmovsd %xmm3, (%r8)

    # Compute y[i] = alpha * tmp_acc + beta * y_acc
    vmulsd %xmm5, %xmm3, %xmm7      # alpha * tmp_acc
    vmulsd %xmm6, %xmm4, %xmm4      # beta * y_acc
    vaddsd %xmm7, %xmm4, %xmm4      # alpha * tmp_acc + beta * y_acc

    # Store y[i]
    vmovsd %xmm4, (%r9)

    # Next row
    incq %r15
    cmpq %rbx, %r15
    jl .Louter

.Ldone:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
