.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9

    movq    %rdi, %r14          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %rbx          # A
    movq    %rcx, %r12          # B

    leaq    (%rsi, %rsi*7), %r15   # stride = n*8

    # 0.2 in ymm1
    movsd   $0.2, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1

    cmpq    $0, %r14
    jle     .Lend

    leaq    (%r13, $-2), %r9    # interior = n-2

.Ltime:
    # Pass 1: A -> B
    movq    $1, %r10
.LrowA2B:
    cmpq    %r9, %r10
    jg      .Lpass1_done

    movq    %r15, %r8
    imulq   %r10, %r8
    addq    %rbx, %r8           # baseA_i

    movq    %r15, %r11
    imulq   %r10, %r11
    addq    %r12, %r11          # baseB_i

    leaq    (%r13, $-4), %rdx   # vec_bound = n-4
    movq    $1, %rcx

.LvecA2B:
    cmpq    %rdx, %rcx
    jge     .LscalarA2B

    leaq    (%r8, %rcx*8), %rax  # acenter

    vmovupd (%rax), %ymm0             # center
    vmovupd -%r15(%rax), %ymm2        # up
    vmovupd %r15(%rax), %ymm3         # down
    vmovupd -8(%rax), %ymm4           # left
    vmovupd 8(%rax), %ymm5            # right

    vaddpd  %ymm2, %ymm0, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm8
    vaddpd  %ymm5, %ymm8, %ymm9
    vmulpd  %ymm1, %ymm9, %ymm10

    vmovupd %ymm10, (%r11, %rcx*8)

    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .LvecA2B

.LscalarA2B:
    cmpq    %r9, %rcx
    jg      .Lnext_row_A2B
.Lscalar_iter_A2B:
    leaq    (%r8, %rcx*8), %rax
    movsd   (%rax), %xmm2
    movsd   -8(%rax), %xmm3
    movsd   8(%rax), %xmm4
    movsd   -%r15(%rax), %xmm5
    movsd   %r15(%rax), %xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   $0.2, %xmm2
    movsd   %xmm2, (%r11, %rcx*8)
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .Lscalar_iter_A2B

.Lnext_row_A2B:
    addq    $1, %r10
    cmpq    %r9, %r10
    jle     .LrowA2B

.Lpass1_done:
    # Pass 2: B -> A
    movq    $1, %r10
.LrowB2A:
    cmpq    %r9, %r10
    jg      .Ltime_done

    movq    %r15, %r8
    imulq   %r10, %r8
    addq    %r12, %r8           # baseB_i (source)

    movq    %r15, %r11
    imulq   %r10, %r11
    addq    %rbx, %r11          # baseA_i (dest)

    leaq    (%r13, $-4), %rdx
    movq    $1, %rcx

.LvecB2A:
    cmpq    %rdx, %rcx
    jge     .LscalarB2A

    leaq    (%r8, %rcx*8), %rax

    vmovupd (%rax), %ymm0
    vmovupd -%r15(%rax), %ymm2
    vmovupd %r15(%rax), %ymm3
    vmovupd -8(%rax), %ymm4
    vmovupd 8(%rax), %ymm5

    vaddpd  %ymm2, %ymm0, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm8
    vaddpd  %ymm5, %ymm8, %ymm9
    vmulpd  %ymm1, %ymm9, %ymm10

    vmovupd %ymm10, (%r11, %rcx*8)

    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .LvecB2A

.LscalarB2A:
    cmpq    %r9, %rcx
    jg      .Lnext_row_B2A
.Lscalar_iter_B2A:
    leaq    (%r8, %rcx*8), %rax
    movsd   (%rax), %xmm2
    movsd   -8(%rax), %xmm3
    movsd   8(%rax), %xmm4
    movsd   -%r15(%rax), %xmm5
    movsd   %r15(%rax), %xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   $0.2, %xmm2
    movsd   %xmm2, (%r11, %rcx*8)
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jle     .Lscalar_iter_B2A

.Lnext_row_B2A:
    addq    $1, %r10
    cmpq    %r9, %r10
    jle     .LrowB2A

.Ltime_done:
    decq    %r14
    cmpq    $0, %r14
    jg      .Ltime

.Lend:
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
