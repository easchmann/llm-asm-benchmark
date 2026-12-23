# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    leaq    (%rdi,%rdi), %r8        # number of passes = 2*tsteps
    movq    %rsi, %r9
    shlq    $3, %r9                 # row stride in bytes
    movq    %r9, %rbx
    negq    %rbx                    # -stride
    leaq    -2(%rsi), %r13          # interior size m = n-2
    vbroadcastsd .Lc02(%rip), %ymm15

.Lpass:
    # src = %rdx, dst = %rcx
    leaq    (%rdx,%r9), %r10        # src row 1
    leaq    (%rcx,%r9), %r11        # dst row 1
    movq    %r13, %r12              # row counter

.Lrow:
    leaq    8(%r10), %rdi           # &src[i][1]
    leaq    8(%r11), %rsi           # &dst[i][1]
    movq    %r13, %rax              # column counter

    cmpq    $4, %rax
    jb      .Lscalar
.Lvec:
    vmovupd (%rdi), %ymm0
    vaddpd  -8(%rdi), %ymm0, %ymm0
    vaddpd  8(%rdi), %ymm0, %ymm0
    vaddpd  (%rdi,%r9), %ymm0, %ymm0
    vaddpd  (%rdi,%rbx), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lvec

.Lscalar:
    testq   %rax, %rax
    jz      .Lrowdone
.Lsloop:
    vmovsd  (%rdi), %xmm0
    vaddsd  -8(%rdi), %xmm0, %xmm0
    vaddsd  8(%rdi), %xmm0, %xmm0
    vaddsd  (%rdi,%r9), %xmm0, %xmm0
    vaddsd  (%rdi,%rbx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     .Lsloop

.Lrowdone:
    addq    %r9, %r10
    addq    %r9, %r11
    decq    %r12
    jnz     .Lrow

    xchgq   %rdx, %rcx              # swap src/dst for next half-step
    decq    %r8
    jnz     .Lpass

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
