.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                 # 32-byte stack frame (16-byte aligned)

    # Save alpha, beta from xmm0, xmm1
    vmovsd  %xmm0, (%rsp)             # alpha
    vmovsd  %xmm1, 8(%rsp)            # beta

    # Register assignment:
    # rbx = n (outer loop bound)
    # r12 = i (row index)
    # r13 = current A row pointer
    # r14 = current B row pointer
    # r15 = x base pointer
    # r11 = tmp base pointer
    # r10 = y base pointer
    # r8  = n_vec (n/4)
    # r9  = stride (n*8 bytes)
    # rcx, rdx, rsi, rdi, rax = temporaries

    movq    %rdi, %rbx                # n
    movq    %rsi, %r13                # A base -> A_row
    movq    %rdx, %r14                # B base -> B_row
    movq    %rcx, %r11                # tmp base
    movq    %r8,  %r15                # x base
    movq    %r9,  %r10                # y base

    # Compute n_vec = n/4, rem = n%4, stride = n*8
    movq    %rbx, %rax
    shrq    $2, %rax                  # n/4
    movq    %rax, %r8                 # n_vec
    shlq    $2, %rax                  # n_vec*4
    movq    %rbx, %rcx
    subq    %rax, %rcx                # rem = n - n_vec*4
    movq    %rcx, 16(%rsp)            # store rem
    movq    %rbx, %r9
    shlq    $3, %r9                   # stride = n*8

    xorq    %r12, %r12                # i = 0

.Louter_loop:
    # Initialize pointers for this row
    movq    %r15, %rdx                # x pointer
    movq    %r13, %rsi                # A_row pointer
    movq    %r14, %rdi                # B_row pointer

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0       # dotA
    vxorpd  %ymm1, %ymm1, %ymm1       # dotB

    # Vector inner loop (process 4 doubles per iteration)
    movq    %r8, %rcx                 # n_vec
    testq   %rcx, %rcx
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%rdx), %ymm2             # load 4 x
    vmovupd (%rsi), %ymm3             # load 4 A
    vmovupd (%rdi), %ymm4             # load 4 B

    vmulpd  %ymm3, %ymm2, %ymm5       # x * A
    vaddpd  %ymm5, %ymm0, %ymm0       # dotA +=

    vmulpd  %ymm4, %ymm2, %ymm5       # x * B
    vaddpd  %ymm5, %ymm1, %ymm1       # dotB +=

    addq    $32, %rdx                 # advance x by 4*8
    addq    $32, %rsi                 # advance A_row
    addq    $32, %rdi                 # advance B_row
    decq    %rcx
    jnz     .Lvec_loop

.Lvec_done:
    # Horizontal reduction of ymm0 -> xmm0 (dotA)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # sum in low 64 bits of xmm0

    # Horizontal reduction of ymm1 -> xmm1 (dotB)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       # sum in low 64 bits of xmm1

    # Remainder loop (0..3 elements)
    movq    16(%rsp), %rcx            # rem
    testq   %rcx, %rcx
    jz      .Lrem_done

.Lrem_loop:
    vmovsd  (%rdx), %xmm2             # x[j]
    vmovsd  (%rsi), %xmm3             # A[i][j]
    vmulsd  %xmm3, %xmm2, %xmm4       # xmm4 = x[j] * A[i][j]
    vaddsd  %xmm4, %xmm0, %xmm0       # dotA +=

    vmovsd  (%rdi), %xmm3             # B[i][j]
    vmulsd  %xmm3, %xmm2, %xmm4       # xmm4 = x[j] * B[i][j]
    vaddsd  %xmm4, %xmm1, %xmm1       # dotB +=

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lrem_loop

.Lrem_done:
    # Store dotA to tmp[i]
    vmovsd  %xmm0, (%r11, %r12, 8)

    # Load alpha, beta
    vmovsd  (%rsp), %xmm2             # alpha
    vmovsd  8(%rsp), %xmm3            # beta

    # y[i] = alpha * dotA + beta * dotB
    vmulsd  %xmm2, %xmm0, %xmm0       # alpha * dotA
    vmulsd  %xmm3, %xmm1, %xmm1       # beta * dotB
    vaddsd  %xmm1, %xmm0, %xmm0       # alpha*dotA + beta*dotB

    # Store y[i]
    vmovsd  %xmm0, (%r10, %r12, 8)

    # Next row
    incq    %r12
    addq    %r9, %r13                 # A_row += stride
    addq    %r9, %r14                 # B_row += stride
    cmpq    %rbx, %r12
    jne     .Louter_loop

    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
