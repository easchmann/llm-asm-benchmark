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
    subq    $120, %rsp

    # (Rounding mode already OK; no cvttsd2si used.)

    # scratch area at rsp
    #   [rsp+ 0]  0.125
    #   [rsp+ 8]  row delta = n*8
    #   [rsp+16]  plane delta = n*n*8
    movq    %rsi, %rax
    shl     $3, %rax
    movq    %rax, 8(%rsp)             # rowd = n*8
    imul    %rsi, %rax                # n*8*n = n*n*8
    movq    %rax, 16(%rsp)            # planed
    movabsq $0x3FC0000000000000, %rax # 0.125
    movq    %rax, (%rsp)
    vmovddup (%rsp), %ymm15           # ymm15 = 0.125 x 4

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
    imul    %r13, %rax
    leaq    (%r14, %rax, 8), %rdi    # rdi = &src[i][j][0]
    leaq    (%r15, %rax, 8), %rsi    # rsi = &dst[i][j][0]

    # k from 1, process 8 doubles per iteration; do (n-2) interior values.
    movq    $1, %r10                 # r10 = k (current start)

.Lk_vec_loop:
    # Compute count of remaining: remain = (n-2) - k + 1
    leaq    -2(%r13), %rax
    subq    %r10, %rax
    incq    %rax                     # remain = n-1-k+1 = n-k-1
    cmpq    $8, %rax
    jb      .Lk_tail

    # Vector path: load 8 doubles
    leaq    (%rdi, %r10, 8), %r11    # r11 = &src[i][j][k]

    movq    16(%rsp), %rbx           # planed
    movq    8(%rsp), %rbp            # rowd

    vmovupd  (%r11), %ymm0           # center
    vmovupd  -8(%r11), %ymm1         # k-1
    vmovupd  8(%r11), %ymm2          # k+1

    subq    %rbp, %r11
    vmovupd  (%r11), %ymm3           # j-1
    addq    %rbp, %r11

    addq    %rbp, %r11
    vmovupd  (%r11), %ymm4           # j+1
    subq    %rbp, %r11

    subq    %rbx, %r11
    vmovupd  (%r11), %ymm5           # i-1
    addq    %rbx, %r11

    addq    %rbx, %r11
    vmovupd  (%r11), %ymm6           # i+1

    # Compute diffs: neighbor - center
    vsubpd   %ymm0, %ymm1, %ymm7     # k-1 - c
    vsubpd   %ymm0, %ymm2, %ymm8     # k+1 - c
    vsubpd   %ymm0, %ymm3, %ymm9     # j-1 - c
    vsubpd   %ymm0, %ymm4, %ymm10    # j+1 - c
    vsubpd   %ymm0, %ymm5, %ymm11    # i-1 - c
    vsubpd   %ymm0, %ymm6, %ymm12    # i+1 - c

    # Sum all six diffs
    vaddpd   %ymm7, %ymm8, %ymm7
    vaddpd   %ymm9, %ymm10, %ymm9
    vaddpd   %ymm11, %ymm12, %ymm11
    vaddpd   %ymm7, %ymm9, %ymm7
    vaddpd   %ymm7, %ymm11, %ymm7

    vmulpd   %ymm15, %ymm7, %ymm7
    vaddpd   %ymm0, %ymm7, %ymm7

    leaq    (%rsi, %r10, 8), %r11
    vmovupd  %ymm7, (%r11)

    addq    $8, %r10
    jmp     .Lk_vec_loop

.Lk_tail:
    # calculate remaining = n-2 - k + 1
    leaq    -2(%r13), %rax
    subq    %r10, %rax
    incq    %rax
    testq   %rax, %rax
    jz      .Lk_done

    # Scalar tail
    leaq    (%rdi, %r10, 8), %r11   # &src[i][j][k]
    movq    16(%rsp), %rbx
    movq    8(%rsp), %rbp

    .Lk_scalar:
    movsd    (%r11), %xmm0           # c
    movsd    -8(%r11), %xmm1         # k-1
    movsd    8(%r11), %xmm2          # k+1

    movq    %r11, %rdx
    subq    %rbp, %rdx
    movsd    (%rdx), %xmm3           # j-1
    addq    %rbp, %rdx
    addq    %rbp, %rdx
    movsd    (%rdx), %xmm4           # j+1

    movq    %r11, %rdx
    subq    %rbx, %rdx
    movsd    (%rdx), %xmm5           # i-1
    addq    %rbx, %rdx
    addq    %rbx, %rdx
    movsd    (%rdx), %xmm6           # i+1

    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm5

    movsd    (%rsp), %xmm7           # 0.125
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm0

    leaq    (%rsi, %r10, 8), %rdx
    movsd    %xmm0, (%rdx)

    incq    %r10
    subq    $1, %rax
    jnz     .Lk_scalar

.Lk_done:
    incq    %r9
    jmp     .Lj_loop

.Lj_done:
    incq    %r8
    jmp     .Li_loop

.Li_done:
    # swap src and dst for next tstep
    movq    %r15, %r11
    movq    %r14, %r15
    movq    %r11, %r14

    decq    %r12
    jmp     .Ltsteps_loop

.Ldone:
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   heat3d, .-heat3d
