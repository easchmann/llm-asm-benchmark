    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .Lc02(%rip), %ymm15     # 0.2 in all lanes (low lane = scalar)
    leaq    (,%rsi,8), %r10              # row stride in bytes
    leaq    -1(%rsi), %r11               # n-1 (exclusive upper bound for interior)

.Ltstep:
    movq    %rdx, %r8                    # src = A
    movq    %rcx, %r9                    # dst = B
    movl    $2, %ebx                     # two half-steps

.Lphase:
    movq    $1, %r12                     # i = 1
.Lrow:
    movq    %r12, %rax
    imulq   %r10, %rax
    leaq    (%r8,%rax), %r13             # src row i
    leaq    (%r9,%rax), %r14             # dst row i
    leaq    (%r13,%r10), %rbp            # src row i+1
    movq    %r13, %rax
    subq    %r10, %rax                   # src row i-1
    movq    $1, %r15                     # j = 1

.Lvec:
    leaq    4(%r15), %rsi
    cmpq    %r11, %rsi                   # need j+3 <= n-2  <=> j+4 <= n-1
    jg      .Lscalar
    vmovupd (%r13,%r15,8), %ymm0         # A[i][j]
    vaddpd  -8(%r13,%r15,8), %ymm0, %ymm0  # + A[i][j-1]
    vaddpd  8(%r13,%r15,8), %ymm0, %ymm0   # + A[i][j+1]
    vaddpd  (%rbp,%r15,8), %ymm0, %ymm0    # + A[i+1][j]
    vaddpd  (%rax,%r15,8), %ymm0, %ymm0    # + A[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r15,8)
    addq    $4, %r15
    jmp     .Lvec

.Lscalar:
    cmpq    %r11, %r15                   # j <= n-2
    jge     .Lrowend
    vmovsd  (%r13,%r15,8), %xmm0
    vaddsd  -8(%r13,%r15,8), %xmm0, %xmm0
    vaddsd  8(%r13,%r15,8), %xmm0, %xmm0
    vaddsd  (%rbp,%r15,8), %xmm0, %xmm0
    vaddsd  (%rax,%r15,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r15,8)
    incq    %r15
    jmp     .Lscalar

.Lrowend:
    incq    %r12
    cmpq    %r11, %r12                   # i <= n-2
    jl      .Lrow

    xchgq   %r8, %r9                     # swap src/dst
    decl    %ebx
    jnz     .Lphase

    decq    %rdi
    jnz     .Ltstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
