    .section .rodata
    .align 8
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # rbx/rbp alternate between source and destination array bases.
    movq    %rdx, %rbx              # source = A
    movq    %rcx, %rbp              # destination = B

    # Each time step consists of two complete array-to-array passes.
    leaq    (%rdi,%rdi), %rax
    movq    %rax, (%rsp)            # remaining passes = 2 * tsteps

    movq    %rsi, %rax
    subq    $2, %rax
    movq    %rax, 8(%rsp)           # interior extent = n - 2

    leaq    0(,%rsi,8), %r12        # row stride in bytes = 8*n
    movq    %r12, %r14
    negq    %r14                    # negative row stride

    imulq   %rsi, %rsi
    leaq    0(,%rsi,8), %r13        # plane stride in bytes = 8*n*n
    movq    %r13, %r15
    negq    %r15                    # negative plane stride

    vbroadcastsd .LC_eighth(%rip), %ymm15

.Lpass:
    # Start with slice i = 1.
    leaq    (%rbx,%r13), %r8
    leaq    (%rbp,%r13), %r9
    movq    8(%rsp), %r10           # number of interior i slices

.Li_loop:
    # Start with row j = 1.
    leaq    (%r8,%r12), %rax
    leaq    (%r9,%r12), %rdx
    movq    8(%rsp), %r11           # number of interior j rows

.Lj_loop:
    # Start with column k = 1.
    leaq    8(%rax), %rdi           # source pointer
    leaq    8(%rdx), %rsi           # destination pointer
    movq    8(%rsp), %rcx           # number of interior k elements

.Lvector_check:
    cmpq    $4, %rcx
    jb      .Lscalar_check

    # Sum the six neighboring values.  The original expression simplifies to
    #   0.125 * (sum_of_six_neighbors + 2 * center).
    vmovupd -8(%rdi), %ymm0         # A[i][j][k-1]
    vmovupd 8(%rdi), %ymm1          # A[i][j][k+1]
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rdi,%r14), %ymm1      # A[i][j-1][k]
    vmovupd (%rdi,%r12), %ymm2      # A[i][j+1][k]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rdi,%r15), %ymm1      # A[i-1][j][k]
    vmovupd (%rdi,%r13), %ymm2      # A[i+1][j][k]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rdi), %ymm1           # center
    vaddpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lvector_check

.Lscalar_check:
    testq   %rcx, %rcx
    jz      .Lrow_done

.Lscalar_loop:
    vmovsd  -8(%rdi), %xmm0
    vmovsd  8(%rdi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rdi,%r14), %xmm1
    vmovsd  (%rdi,%r12), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rdi,%r15), %xmm1
    vmovsd  (%rdi,%r13), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    subq    $1, %rcx
    jnz     .Lscalar_loop

.Lrow_done:
    addq    %r12, %rax
    addq    %r12, %rdx
    subq    $1, %r11
    jnz     .Lj_loop

    addq    %r13, %r8
    addq    %r13, %r9
    subq    $1, %r10
    jnz     .Li_loop

    # The next pass computes the other array from the one just produced.
    xchgq   %rbx, %rbp
    subq    $1, (%rsp)
    jnz     .Lpass

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
