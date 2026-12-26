    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    imulq   $2, %rdi, %rdi          # rdi = 2 * tsteps

    # r15 = 8 * n * n
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # load 0.125 into ymm15
    vbroadcastsd .Lcst(%rip), %ymm15

    # r11 = 1 + ((n-2) & -4)  -- vector k upper bound
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax
    movq    %rax, %r11

.Lhalf_loop:
    # i loop: i = 1 .. n-2
    movq    $1, %r8
.Li_loop:
    cmpq    %rsi, %r8
    jge     .Lhalf_done

    # j loop: j = 1 .. n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    %rsi, %r9
    jge     .Li_next

    # rax = source line pointer: ((i*n + j)*n) * 8
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %rdx, %rax              # + source base (rdx)

    # r14 = destination line pointer (same offset in rcx)
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14

    # rbx = rax - r15 (i-1 line)
    movq    %rax, %rbx
    subq    %r15, %rbx

    # rbp = rax + r15 (i+1 line)
    movq    %rax, %rbp
    addq    %r15, %rbp

    # compute 8*n in r13, then j±1 pointers
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n

    movq    %rax, %r12
    subq    %r13, %r12              # r12 = rax - 8*n (j-1)

    movq    %rax, %r13
    addq    %rsi, %r13
    shlq    $3, %r13                # r13 = rax + 8*n (j+1)

    # k loop: k = 1
    movq    $1, %r10

.Lk_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # load center c
    vmovupd (%rax,%r10,8), %ymm0

    # d_i = (i+1) - (c+c) + (i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    vaddpd  %ymm0, %ymm0, %ymm3
    vsubpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1

    # d_j = (j+1) - (c+c) + (j-1)
    vmovupd (%r13,%r10,8), %ymm2
    vmovupd (%r12,%r10,8), %ymm3
    vaddpd  %ymm0, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2

    # d_k = (k+1) - (c+c) + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd  %ymm0, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3

    # sum differences and scale
    vaddpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0

    vmovupd %ymm0, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %rsi, %r10
    jge     .Lj_next

    # scalar element
    movsd   (%rax,%r10,8), %xmm0

    # d_i
    movsd   (%rbp,%r10,8), %xmm1
    movsd   (%rbx,%r10,8), %xmm2
    movapd  %xmm0, %xmm3
    addpd   %xmm0, %xmm3
    subpd   %xmm3, %xmm1
    addpd   %xmm2, %xmm1

    # d_j
    movsd   (%r13,%r10,8), %xmm2
    movsd   (%r12,%r10,8), %xmm3
    movapd  %xmm0, %xmm4
    addpd   %xmm0, %xmm4
    subpd   %xmm4, %xmm2
    addpd   %xmm3, %xmm2

    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    movsd   -8(%rax,%r10,8), %xmm4
    movapd  %xmm0, %xmm5
    addpd   %xmm0, %xmm5
    subpd   %xmm5, %xmm3
    addpd   %xmm4, %xmm3

    # sum and scale
    addpd   %xmm1, %xmm2
    addpd   %xmm3, %xmm2
    mulsd   .Lcst(%rip), %xmm2
    addpd   %xmm0, %xmm2
    movsd   %xmm2, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar

.Lj_next:
    incq    %r9
    jmp     .Lj_loop

.Li_next:
    incq    %r8
    jmp     .Li_loop

.Lhalf_done:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.Lcst:
    .double 0.125

.Lend:
.size heat3d, .Lend - heat3d
