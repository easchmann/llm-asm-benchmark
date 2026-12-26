    .text
    .globl jacobi2d
    .type jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r9               # src = A
    movq    %rcx, %r10              # dst = B
    leaq    (,%rsi,8), %rbx         # row stride in bytes
    leaq    -1(%rsi), %r12          # j end (exclusive) = n-1
    addq    %rdi, %rdi              # total sweeps = 2*tsteps
    vbroadcastsd .Lc02(%rip), %ymm15

.Lsweep:
    movq    %r9, %r11
    addq    %rbx, %r11              # src row 1
    movq    %r10, %rax
    addq    %rbx, %rax              # dst row 1
    leaq    -2(%rsi), %r8           # rows to process = n-2

.Lrow:
    movq    %r11, %r14
    subq    %rbx, %r14              # src row i-1
    leaq    (%r11,%rbx), %r15       # src row i+1
    movl    $1, %r13d               # j = 1

.Lvec:
    leaq    4(%r13), %rcx
    cmpq    %r12, %rcx
    ja      .Lscalar
    vmovupd (%r11,%r13,8), %ymm0
    vaddpd  -8(%r11,%r13,8), %ymm0, %ymm0
    vaddpd  8(%r11,%r13,8), %ymm0, %ymm0
    vaddpd  (%r15,%r13,8), %ymm0, %ymm0
    vaddpd  (%r14,%r13,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r13,8)
    addq    $4, %r13
    jmp     .Lvec

.Lscalar:
    cmpq    %r12, %r13
    jae     .Lrowend
    vmovsd  (%r11,%r13,8), %xmm0
    vaddsd  -8(%r11,%r13,8), %xmm0, %xmm0
    vaddsd  8(%r11,%r13,8), %xmm0, %xmm0
    vaddsd  (%r15,%r13,8), %xmm0, %xmm0
    vaddsd  (%r14,%r13,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r13,8)
    incq    %r13
    jmp     .Lscalar

.Lrowend:
    addq    %rbx, %r11
    addq    %rbx, %rax
    decq    %r8
    jnz     .Lrow

    xchgq   %r9, %r10               # swap src/dst
    decq    %rdi
    jnz     .Lsweep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
