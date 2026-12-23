    .text
    .globl heat3d
    .type heat3d, @function
# void heat3d(long tsteps, long n, double *A, double *B)
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    addq    %rdi, %rdi              # number of sweeps = 2*tsteps
    movq    %rdi, (%rsp)

    leaq    (,%rsi,8), %r8          # row stride in bytes
    movq    %r8, %r9
    imulq   %rsi, %r9               # plane stride in bytes
    leaq    -4(%rsi), %rdi          # vector limit: k < n-4
    decq    %rsi                    # rsi = n-1 (k end, exclusive)

    movabsq $0x3FC0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # rdx = src, rcx = dst
.Lsweep:
    leaq    (%rdx,%r9), %r12
    addq    %r8, %r12               # src + (1,1,0)
    leaq    (%rcx,%r9), %rbp
    addq    %r8, %rbp               # dst + (1,1,0)
    leaq    -1(%rsi), %r10          # i count = n-2
.Li:
    leaq    -1(%rsi), %r11          # j count = n-2
.Lj:
    leaq    (%r12,%r8), %r13        # j+1
    movq    %r12, %r14
    subq    %r8, %r14               # j-1
    leaq    (%r12,%r9), %r15        # i+1
    movq    %r12, %rbx
    subq    %r9, %rbx               # i-1
    movl    $1, %eax
.Lvec:
    cmpq    %rdi, %rax
    jge     .Lscalar
    vmovupd (%r12,%rax,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1     # 2*A
    vmovupd (%r15,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%rax,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r14,%rax,8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd 8(%r12,%rax,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r12,%rax,8), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Lscalar:
    cmpq    %rsi, %rax
    jge     .Lrowdone
    vmovsd  (%r12,%rax,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%r15,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%r13,%rax,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r14,%rax,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%r12,%rax,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r12,%rax,8), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp,%rax,8)
    incq    %rax
    jmp     .Lscalar
.Lrowdone:
    addq    %r8, %r12
    addq    %r8, %rbp
    decq    %r11
    jnz     .Lj
    addq    %r8, %r12               # skip j = n-1 and j = 0 rows
    addq    %r8, %r12
    addq    %r8, %rbp
    addq    %r8, %rbp
    decq    %r10
    jnz     .Li

    xchgq   %rcx, %rdx              # swap src/dst
    decq    (%rsp)
    jnz     .Lsweep

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
