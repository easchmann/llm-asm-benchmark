# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .Lf0p2(%rip), %ymm15   # all lanes = 0.2

    movq    %rsi, %r11
    shlq    $3, %r11                    # r11 = row stride in bytes (8*n)
    leaq    -2(%rsi), %r12              # r12 = n-2 = interior extent
    movq    %r12, %r13
    shrq    $2, %r13                    # r13 = #(4-wide vector chunks)

    movq    %rdx, %rbx                  # rbx = src (starts as A)
    movq    %rcx, %rbp                  # rbp = dst (starts as B)

.Ltstep:
    movl    $2, %r15d                   # two passes: A->B, then B->A
.Lpass:
    leaq    (%rbx,%r11), %r8            # r8  = src row i   (i starts at 1)
    leaq    (%rbp,%r11), %r9            # r9  = dst row i
    movq    %rbx, %r14                  # r14 = src row i-1
    leaq    (%rbx,%r11,2), %rsi         # rsi = src row i+1 (n no longer needed)
    movq    %r12, %r10                  # r10 = interior row counter (n-2)

.Lrow:
    xorl    %eax, %eax                  # rax = byte offset of column j-1 (j starts at 1)
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jz      .Ltail_setup

.Lvec:                                  # dst[i][j..j+3] = 0.2*(c+l+r+u+d)
    vmovupd 8(%r8,%rax),  %ymm0         # src[i][j]
    vmovupd (%r8,%rax),   %ymm1         # src[i][j-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 16(%r8,%rax), %ymm1         # src[i][j+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r14,%rax), %ymm1         # src[i-1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rsi,%rax), %ymm1         # src[i+1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r9,%rax)          # dst[i][j..j+3]
    addq    $32, %rax
    decq    %rcx
    jnz     .Lvec

.Ltail_setup:                           # remaining (n-2)&3 interior columns
    movl    %r12d, %ecx
    andl    $3, %ecx
    jz      .Lnextrow
.Ltail:
    vmovsd  8(%r8,%rax),  %xmm0
    vaddsd  (%r8,%rax),   %xmm0, %xmm0
    vaddsd  16(%r8,%rax), %xmm0, %xmm0
    vaddsd  8(%r14,%rax), %xmm0, %xmm0
    vaddsd  8(%rsi,%rax), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r9,%rax)
    addq    $8, %rax
    decl    %ecx
    jnz     .Ltail

.Lnextrow:
    addq    %r11, %r8
    addq    %r11, %r9
    addq    %r11, %r14
    addq    %r11, %rsi
    decq    %r10
    jnz     .Lrow

    xchgq   %rbx, %rbp                  # swap src/dst for the second pass
    decq    %r15
    jnz     .Lpass

    decq    %rdi                        # next time step
    jnz     .Ltstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lf0p2:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
