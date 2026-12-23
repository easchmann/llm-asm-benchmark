    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $32, %rsp

    # Save alpha and beta in the local area (NOT overwriting saved registers)
    # Local area is from rbp-88 to rbp-57
    movsd   %xmm0, -56(%rbp)       # alpha
    movsd   %xmm1, -64(%rbp)       # beta

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # B
    movq    %rcx, %r15          # tmp
    movq    %r8,  %rbx          # x
    movq    %r9,  %r11          # y

    testq   %r12, %r12
    je      .Ldone

    xorq    %rsi, %rsi           # i = 0

.Louter:
    # Compute row offset: i * n
    movq    %r12, %rax
    imulq   %rsi, %rax           # rax = i * n
    movq    %rax, %rcx           # save i*n for later address computation
    leaq    (%r13, %rax, 8), %r8    # r8 = &A[i*n]
    leaq    (%r14, %rax, 8), %r9    # r9 = &B[i*n]
    movq    %rbx, %r10              # r10 = &x[0]

    # Initialize 256-bit accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # acc_A
    vxorpd  %ymm3, %ymm3, %ymm3     # acc_B

    # Inner loop: 4 doubles at a time
    movq    %r12, %rax
    shrq    $2, %rax                # rax = n/4

.Linner4:
    jz      .Linner4_done
    vmovupd (%r8), %ymm4
    vmulpd  (%r10), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r9), %ymm5
    vmulpd  (%r10), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    decq    %rax
    jmp     .Linner4
.Linner4_done:

    # Remainder: process n%4 elements, add to lane 0
    movq    %r12, %rax
    andq    $3, %rax

.Lrem:
    jz      .Lsum_acc
    movsd   (%r8), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm2
    movsd   (%r9), %xmm4
    mulsd   (%r10), %xmm4
    addsd   %xmm4, %xmm3
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    decq    %rax
    jmp     .Lrem

.Lsum_acc:
    # Horizontal sum of ymm2 (4 lanes) -> xmm4[0]
    vextractf128 $0, %ymm2, %xmm4
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    movhlps %xmm4, %xmm5
    addsd   %xmm5, %xmm4

    # Horizontal sum of ymm3 (4 lanes) -> xmm5[0]
    vextractf128 $0, %ymm3, %xmm5
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    movhlps %xmm5, %xmm6
    addsd   %xmm6, %xmm5

    # Store tmp[i] = dot_A
    leaq    (%r15, %rcx, 8), %rax
    movsd   %xmm4, (%rax)

    # y[i] = alpha * dot_A + beta * dot_B
    mulsd   -56(%rbp), %xmm4         # xmm4 = alpha * dot_A
    mulsd   -64(%rbp), %xmm5        # xmm5 = beta * dot_B
    addsd   %xmm5, %xmm4            # xmm4 = alpha*dot_A + beta*dot_B
    leaq    (%r11, %rcx, 8), %rax
    movsd   %xmm4, (%rax)

    # Next row
    incq    %rsi
    cmpq    %r12, %rsi
    jl      .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
