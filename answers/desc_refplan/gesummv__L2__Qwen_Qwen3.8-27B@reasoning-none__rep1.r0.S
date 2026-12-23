    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    testq   %rdi, %rdi
    je      .Lend

    movq    %rdi, %r12              # r12 = n
    # Save alpha and beta in callee-saved xmm registers
    movapd  %xmm0, %xmm6            # xmm6 = alpha
    movapd  %xmm1, %xmm7            # xmm7 = beta

    movq    $0, %r13                # r13 = row index i

.Lrow_loop:
    # Accumulators for dot products
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    # Column counter
    movq    $0, %r10

    # Vector part
    movq    %r12, %rax
    andq    $-4, %rax

    cmpq    %rax, %r10
    jge     .Lscalar_part

.Lvec_loop:
    vmovupd (%r8, %r10, 8), %ymm4
    vmovupd (%rsi, %r10, 8), %ymm5
    vmovupd (%rdx, %r10, 8), %ymm6

    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %r10
    cmpq    %rax, %r10
    jl      .Lvec_loop

.Lscalar_part:
    cmpq    %r12, %r10
    jge     .Lreduce

.Lscalar_loop:
    movsd   (%r8, %r10, 8), %xmm5
    movsd   (%rsi, %r10, 8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%rdx, %r10, 8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2
    vextractf128 $1, %ymm2, %xmm4
    addpd   %xmm4, %xmm2
    movhlps %xmm2, %xmm4
    addpd   %xmm4, %xmm2

    # Reduce ymm3
    vextractf128 $1, %ymm3, %xmm4
    addpd   %xmm4, %xmm3
    movhlps %xmm3, %xmm4
    addpd   %xmm4, %xmm3

    # xmm2 = dot(A_row, x), xmm3 = dot(B_row, x)
    # tmp[i] = dot(A_row, x)
    movsd   %xmm2, (%rcx, %r13, 8)

    # y[i] = alpha * dot(A_row, x) + beta * dot(B_row, x)
    # alpha = xmm6, beta = xmm7
    mulsd   %xmm2, %xmm4            # xmm4 = alpha * A_dot
    mulsd   %xmm3, %xmm5            # xmm5 = beta * B_dot
    addsd   %xmm5, %xmm4            # xmm4 = result
    movsd   %xmm4, (%r9, %r13, 8)   # y[i] = result

    # Advance to next row
    addq    $1, %r13
    cmpq    %r12, %r13
    je      .Ldone

    # Advance row pointers by 8*n
    leaq    0(,%r12,8), %rax
    addq    %rax, %rsi
    addq    %rax, %rdx
    jmp     .Lrow_loop

.Ldone:
.Lend:
    vzeroupper
    ret

    .size gesummv, .-gesummv
