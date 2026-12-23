    .text
    .section .rodata
    .align 8
.LC_eighth:
    .double 0.125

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
    subq    $24, %rsp

    leaq    -2(%rsi), %rax          # m = n-2 (interior count)
    movq    %rax, 0(%rsp)
    andq    $-4, %rax               # m4 = m & ~3
    movq    %rax, 8(%rsp)

    addq    %rdi, %rdi              # number of sweeps = 2*tsteps
    leaq    0(,%rsi,8), %r8         # row stride bytes = n*8
    movq    %r8, %r9
    imulq   %rsi, %r9               # plane stride bytes = n*n*8

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lsweep:
    movl    $1, %r10d               # i = 1
.Li:
    movl    $1, %r11d               # j = 1
.Lj:
    # offset = ((i*n + j)*n + 1)*8
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    imulq   %rsi, %rax
    incq    %rax
    shlq    $3, %rax

    leaq    (%rdx,%rax), %rbx       # p  = &src[i][j][1]
    leaq    (%rcx,%rax), %rbp       # q  = &dst[i][j][1]
    leaq    (%rbx,%r9), %r12        # p + plane
    movq    %rbx, %r13
    subq    %r9, %r13               # p - plane
    leaq    (%rbx,%r8), %r14        # p + row
    movq    %rbx, %r15
    subq    %r8, %r15               # p - row

    xorl    %eax, %eax              # k index (elements)
    cmpq    8(%rsp), %rax
    jae     .Lscalar_check

.Lvec:
    vmovupd (%rbx,%rax,8), %ymm0            # c
    vaddpd  %ymm0, %ymm0, %ymm1             # 2c

    vmovupd (%r12,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm3

    vmovupd (%r14,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r15,%rax,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    vmovupd 8(%rbx,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rbx,%rax,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    vmovupd %ymm3, (%rbp,%rax,8)

    addq    $4, %rax
    cmpq    8(%rsp), %rax
    jb      .Lvec

.Lscalar_check:
    cmpq    0(%rsp), %rax
    jae     .Lj_next

.Lscalar:
    vmovsd  (%rbx,%rax,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%r12,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm3

    vmovsd  (%r14,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r15,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3

    vmovsd  8(%rbx,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%rbx,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3

    vmovsd  %xmm3, (%rbp,%rax,8)

    incq    %rax
    cmpq    0(%rsp), %rax
    jb      .Lscalar

.Lj_next:
    incq    %r11
    cmpq    0(%rsp), %r11           # j <= n-2
    jbe     .Lj

    incq    %r10
    cmpq    0(%rsp), %r10           # i <= n-2
    jbe     .Li

    xchgq   %rdx, %rcx              # swap src/dst
    decq    %rdi
    jnz     .Lsweep

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d

    .section .note.GNU-stack,"",@progbits
