# void heat3d(long tsteps, long n, double *A, double *B)
# SysV: rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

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

    vbroadcastsd .Lc0125(%rip), %ymm15

    addq    %rdi, %rdi              # number of passes = 2*tsteps
    leaq    0(,%rsi,8), %r9         # row stride in bytes = n*8
    movq    %r9, %r10
    imulq   %rsi, %r10              # plane stride in bytes = n*n*8
    leaq    -2(%rsi), %r8           # m = n-2 interior count

.Lpass:
    # offset of element (1,1,1) in bytes
    movq    %r10, %rbp
    addq    %r9, %rbp
    addq    $8, %rbp
    movq    %r8, %rbx               # i counter
.Li:
    movq    %r8, %r12               # j counter
.Lj:
    leaq    (%rdx,%rbp), %r14       # src pointer
    leaq    (%rcx,%rbp), %r15       # dst pointer
    movq    %r8, %r13               # k remaining
.Lk4:
    cmpq    $4, %r13
    jb      .Lk1
    movq    %r14, %rax
    subq    %r10, %rax              # i-1 pointer
    movq    %r14, %r11
    subq    %r9, %r11               # j-1 pointer

    vmovupd (%r14), %ymm0           # c
    vaddpd  %ymm0, %ymm0, %ymm1     # 2c

    vmovupd (%r14,%r10), %ymm2      # i+1
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    vmovupd (%r14,%r9), %ymm3       # j+1
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r11), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    vmovupd 8(%r14), %ymm4          # k+1
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r14), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15)

    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %r13
    jmp     .Lk4

.Lk1:
    testq   %r13, %r13
    jz      .Ljend
.Lk1loop:
    movq    %r14, %rax
    subq    %r10, %rax
    movq    %r14, %r11
    subq    %r9, %r11

    vmovsd  (%r14), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    vmovsd  (%r14,%r10), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    vmovsd  (%r14,%r9), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r11), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vmovsd  8(%r14), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r14), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)

    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .Lk1loop

.Ljend:
    addq    %r9, %rbp               # next row
    decq    %r12
    jnz     .Lj

    leaq    (%rbp,%r9,2), %rbp      # skip 2 boundary rows to next plane
    decq    %rbx
    jnz     .Li

    xchgq   %rdx, %rcx              # swap src/dst
    decq    %rdi
    jnz     .Lpass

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
