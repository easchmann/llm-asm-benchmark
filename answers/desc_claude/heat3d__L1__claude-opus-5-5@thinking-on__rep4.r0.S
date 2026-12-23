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

    movq    %rsi, %r8
    shlq    $3, %r8                 # r8  = row stride (n*8)
    movq    %r8, %r10
    imulq   %rsi, %r10              # r10 = plane stride (n*n*8)
    movq    %r8, %r9
    negq    %r9                     # r9  = -row stride
    movq    %r10, %r11
    negq    %r11                    # r11 = -plane stride

    vbroadcastsd .LC_eighth(%rip), %ymm15

    addq    %rdi, %rdi              # number of sweeps = 2*tsteps

.Lsweep:
    # src = rdx, dst = rcx
    movq    %rcx, %rbx
    subq    %rdx, %rbx              # rbx = dst - src (bytes)
    leaq    8(%rdx,%r10), %rbp
    addq    %r8, %rbp               # rbp -> src(1,1,1)
    movq    %rsi, %r12
    subq    $2, %r12                # i count

.Li:
    movq    %rbp, %r15
    movq    %rsi, %r13
    subq    $2, %r13                # j count

.Lj:
    movq    %r15, %rax
    movq    %rsi, %r14
    subq    $2, %r14                # k count
    cmpq    $4, %r14
    jl      .Lscalar

.Lvec:
    vmovupd (%rax), %ymm0                   # c
    vaddpd  %ymm0, %ymm0, %ymm1             # 2c
    vmovupd (%rax,%r10), %ymm2              # A[i+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%r11), %ymm2, %ymm2       # + A[i-1]
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm3             # t = c + ...
    vmovupd (%rax,%r8), %ymm2               # A[j+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%r9), %ymm2, %ymm2        # + A[j-1]
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd 8(%rax), %ymm2                  # A[k+1]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rax), %ymm2, %ymm2          # + A[k-1]
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rbx)
    addq    $32, %rax
    subq    $4, %r14
    cmpq    $4, %r14
    jge     .Lvec

.Lscalar:
    testq   %r14, %r14
    jz      .Ljend

.Lsc:
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rax,%r10), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%r11), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm3
    vmovsd  (%rax,%r8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%r9), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  8(%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax,%rbx)
    addq    $8, %rax
    decq    %r14
    jnz     .Lsc

.Ljend:
    addq    %r8, %r15
    decq    %r13
    jnz     .Lj

    addq    %r10, %rbp
    decq    %r12
    jnz     .Li

    xchgq   %rdx, %rcx              # swap roles of A and B
    decq    %rdi
    jnz     .Lsweep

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
