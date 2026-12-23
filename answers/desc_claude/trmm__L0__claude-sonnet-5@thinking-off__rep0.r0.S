.text
.globl trmm
.type trmm,@function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8          # m
    movq    %rsi, %r9          # n
    movq    %rdx, %r10         # A
    movq    %rcx, %r11         # B

    # broadcast alpha into ymm1 / xmm1
    vmovsd  %xmm0, %xmm1, %xmm1
    vshufpd $0, %xmm1, %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = alpha,alpha,alpha,alpha
    vmovapd %xmm1, %xmm2                   # xmm2 = alpha,alpha (for tail)

    xorq    %rbx, %rbx         # i = 0

.Lrow_loop:
    cmpq    %r8, %rbx
    jge     .Lepilogue

    # row base pointer for B[i*n]
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r12    # r12 = &B[i*n]  (Bi row pointer, also accumulation target)

    leaq    1(%rbx), %r13          # k = i+1
    movq    %rbx, %r14             # i (for A index)

    # process columns j in chunks of 4
    xorq    %r15, %r15             # j = 0

.Lcol_loop:
    movq    %r9, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .Lcol_tail_setup

    # load current B[i,j..j+3] into ymm0 accumulator
    vmovupd (%r12,%r15,8), %ymm0

    movq    %r13, %rcx             # k = i+1
.Lk_loop_vec:
    cmpq    %r8, %rcx
    jge     .Lk_done_vec

    # A[k*m + i]
    movq    %rcx, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    movsd   (%r10,%rax,8), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3    # broadcast A[k,i] to all lanes

    # B[k*n + j .. j+3]
    movq    %rcx, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    (%r11,%rax,8), %rdx
    vmovupd (%rdx), %ymm4

    vmulpd  %ymm4, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    incq    %rcx
    jmp     .Lk_loop_vec

.Lk_done_vec:
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r15,8)

    addq    $4, %r15
    jmp     .Lcol_loop

.Lcol_tail_setup:
    cmpq    %r9, %r15
    jge     .Lrow_next

    movsd   (%r12,%r15,8), %xmm0

    movq    %r13, %rcx
.Lk_loop_scalar:
    cmpq    %r8, %rcx
    jge     .Lk_done_scalar

    movq    %rcx, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    movsd   (%r10,%rax,8), %xmm3

    movq    %rcx, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    movsd   (%r11,%rax,8), %xmm4

    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0

    incq    %rcx
    jmp     .Lk_loop_scalar

.Lk_done_scalar:
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, (%r12,%r15,8)

    incq    %r15
    jmp     .Lcol_tail_setup

.Lrow_next:
    incq    %rbx
    jmp     .Lrow_loop

.Lepilogue:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret
    .size trmm, .-trmm
