    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc2:
    .double 2.0

    .text
    .globl heat3d
    .type heat3d, @function
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .Lc0125(%rip), %ymm14
    vbroadcastsd .Lc2(%rip), %ymm15

    leaq    (,%rsi,8), %r8          # row stride bytes = n*8
    movq    %r8, %r9
    imulq   %rsi, %r9               # plane stride bytes = n*n*8
    movq    %r9, %r10
    negq    %r10                    # -plane
    movq    %r8, %r11
    negq    %r11                    # -row
    subq    $2, %rsi                # m = n-2 (interior count)
    addq    %rdi, %rdi              # number of half steps = 2*tsteps

.Lstep:
    movq    %rcx, %r12
    subq    %rdx, %r12              # dst - src
    leaq    8(%rdx,%r9), %r15
    addq    %r8, %r15               # &src[1][1][1]
    movq    %rsi, %r13              # i counter

.Li:
    movq    %r15, %rbp
    movq    %rsi, %r14              # j counter
.Lj:
    movq    %rbp, %rax
    movq    %rsi, %rbx              # k counter
.Lk:
    cmpq    $4, %rbx
    jb      .Ltail
    vmovupd (%rax), %ymm0               # c
    vmulpd  %ymm15, %ymm0, %ymm1        # 2c
    vmovupd (%rax,%r9), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%r10), %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2        # t_i
    vmovupd (%rax,%r8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rax,%r11), %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3        # t_j
    vmovupd 8(%rax), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4        # t_k
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r12)
    addq    $32, %rax
    subq    $4, %rbx
    jmp     .Lk

.Ltail:
    testq   %rbx, %rbx
    jz      .Ljend
.Ltail_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1
    vmovsd  (%rax,%r9), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%r10), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%rax,%r8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rax,%r11), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%r12)
    addq    $8, %rax
    decq    %rbx
    jnz     .Ltail_loop

.Ljend:
    addq    %r8, %rbp
    decq    %r14
    jnz     .Lj

    addq    %r9, %r15
    decq    %r13
    jnz     .Li

    xchgq   %rdx, %rcx              # swap src/dst
    decq    %rdi
    jnz     .Lstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
