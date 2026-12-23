    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # stack layout:
    # [rsp+0] = 0.125 (double)
    # [rsp+8] = rowd = n*8
    # [rsp+16] = planed = n*n*8
    # [rsp+24] = saved rcx (B)
    
    movq    %rsi, %rax
    shl     $3, %rax
    movq    %rax, 8(%rsp)             # rowd = n*8
    imul    %rsi, %rax                # n*n*8
    movq    %rax, 16(%rsp)            # planed = n*n*8
    
    movabsq $0x3FC0000000000000, %rax # 0.125 as double
    movq    %rax, (%rsp)
    
    vbroadcastsd (%rsp), %ymm15       # ymm15 = 0.125, 0.125, 0.125, 0.125

    movq    %rdi, %r12                # r12 = tsteps
    movq    %rsi, %r13                # r13 = n
    movq    %rdx, %r14                # r14 = src (A initially)
    movq    %rcx, %r15                # r15 = dst (B initially)

.Ltsteps_loop:
    testq   %r12, %r12
    jz      .Ldone

    # i = 1 .. n-2
    movq    $1, %r8

.Li_loop:
    leaq    -2(%r13), %rax
    cmpq    %rax, %r8
    jg      .Li_done

    # j = 1 .. n-2
    movq    $1, %r9

.Lj_loop:
    leaq    -2(%r13), %rax
    cmpq    %rax, %r9
    jg      .Lj_done

    # Compute &src[i][j][0] = src + ((i*n + j)*n)*8
    movq    %r8, %rax
    imul    %r13, %rax
    addq    %r9, %rax
    imul    %r13, %rax               # (i*n+j)*n
    leaq    (%r14, %rax, 8), %rdi    # rdi = &src[i][j][0]
    leaq    (%r15, %rax, 8), %rsi    # rsi = &dst[i][j][0]

    # k from 1 to n-2
    movq    $1, %r10
    leaq    -2(%r13), %rax           # rax = n-2
    subq    %r10, %rax               # rax = remaining count = (n-2) - 1 + 1 = n-3 wait...
    
Actually, remain = (n-2) - r10 + 1. With r10=1, remain = n-2.

Hmm, let me restructure.

