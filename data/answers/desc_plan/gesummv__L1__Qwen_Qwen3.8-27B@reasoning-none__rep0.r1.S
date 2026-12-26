    .globl gesummv
    .text

gesummv:
    # System V ABI:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = A
    # %r8  = B
    # %r9  = tmp
    # %rsp+8 = x
    # %rsp+16 = y

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 8(%rsp), %r13      # x
    movq 16(%rsp), %r14     # y
    movq %rcx, %r10         # A
    movq %r8, %r11          # B
    movq %r9, %r12          # tmp
    vmovsd %xmm0, %xmm5     # alpha
    vmovsd %xmm1, %xmm6     # beta
    movq %rdi, %rbx         # n

    testq %rbx, %rbx
    jle .Ldone

    xorq %r15, %r15         # row index i

.Louter:
    # Compute row pointers
    movq %rbx, %rax
    imulq %r15, %rax
    salq %rax, 3
    leaq (%r10,%rax), %rcx  # A row start
    leaq (%r11,%rax), %rdx  # B row start

    movq %r15, %rax
    salq %rax, 3
    leaq (%r12,%rax), %r8   # tmp + i*8
    leaq (%r14,%rax), %r9   # y + i*8

    # Initialize accumulators
    vzeroall
    movq %rbx, %r15         # remaining columns

    movq %r13, %rsi         # x pointer

    # Vector loop: 4 doubles at a time
.Lvec_loop:
    cmpq $4, %r15
    jl .Lvec_end

    vmovupd (%rcx), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2

    vmulpd %ymm0, %ymm2, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    vmulpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4

    addq $32, %rcx
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %r15
    jmp .Lvec_loop

.Lvec_end:
    # Scalar remainder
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
    # Reduce ymm3 to scalar sum in xmm3
    vextractf128 $1, %ymm3, %ymm7
    vaddpd %ymm3, %ymm7, %ymm7
    vextractf128 $0, %ymm7, %xmm7
    haddpd %xmm7, %xmm7
    vmovsd %xmm7, %xmm3

    # Reduce ymm4 to scalar sum in xmm4
    vextractf128 $1, %ymm4, %ymm7
    vaddpd %ymm4, %ymm7, %ymm7
    vextractf128 $0, %ymm7, %xmm7
    haddpd %xmm7, %xmm7
    vmovsd %xmm7, %xmm4

    # tmp[i] = xmm3
    vmovsd %xmm3, (%r8)

    # y[i] = alpha * xmm3 + beta * xmm4
    vmulsd %xmm5, %xmm3, %xmm7
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4
    vmovsd %xmm4, (%r9)

    # Next row
    incq %r15
    cmpq %rbx, %r15
    jl .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret
