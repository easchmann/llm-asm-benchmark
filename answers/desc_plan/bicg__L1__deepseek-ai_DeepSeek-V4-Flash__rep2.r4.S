    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # s
    movq    %r8,  %r15          # q
    movq    %r9,  %rbp          # p
    movq    56(%rsp), %r10      # r

    # Zero s[0..m-1]
    xorpd   %xmm8, %xmm8
    xorq    %rax, %rax
.Lzero_loop:
    cmpq    %rbx, %rax
    jge     .Lzero_done
    movsd   %xmm8, (%r14,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    xorq    %r11, %r11          # i = 0
.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # row_base = A + i*m*8
    movq    %r11, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r13,%rax), %r8

    movsd   (%r10,%r11,8), %xmm7  # r_i

    xorpd   %xmm9, %xmm9        # q_acc = 0.0

    xorq    %rcx, %rcx          # j = 0

    # Vector loop: process 4 at a time
    movq    %rbx, %rax
    andq    $-4, %rax
    cmpq    %rax, %rcx
    jge     .Ltail_begin

.Lmain_loop:
    vmovupd (%r8,%rcx,8), %ymm1    # A[0..3]
    vmovupd (%rbp,%rcx,8), %ymm2   # p[0..3]
    vmulpd  %ymm1, %ymm2, %ymm3    # A*p

    # Horizontal sum of ymm3 into scalar, add to xmm9
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddsd  %xmm3, %xmm9, %xmm9

    # s update
    vbroadcastsd %xmm7, %ymm4
    vmulpd  %ymm4, %ymm1, %ymm5
    vmovupd (%r14,%rcx,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lmain_loop

.Ltail_begin:
.Ltail_loop:
    cmpq    %rbx, %rcx
    jge     .Lstore_q

    movsd   (%r8,%rcx,8), %xmm1    # a
    movsd   (%rbp,%rcx,8), %xmm2   # p[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm9           # q_acc += a*p[j]

    mulsd   %xmm7, %xmm1           # r_i * a
    movsd   (%r14,%rcx,8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rcx,8)

    incq    %rcx
    jmp     .Ltail_loop

.Lstore_q:
    movsd   %xmm9, (%r15,%r11,8)   # q[i]

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size bicg, .-bicg
