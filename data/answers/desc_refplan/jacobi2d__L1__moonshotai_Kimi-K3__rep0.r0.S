    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    addq    %rdi, %rdi              # rdi = 2*tsteps half-steps

    vbroadcastsd .LC0(%rip), %ymm15 # 0.2 in all four lanes

    leaq    -1(%rsi), %r13          # r13 = n - 1 (scalar column limit)
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax                # rax = 1 + ((n - 2) & -4) (vector part limit)

.Lhalf:
    # row pointers for row i = 1
    leaq    (%rdx,%rsi,8), %r10     # source row i
    movq    %rdx, %rbx              # source row i-1
    leaq    (%r10,%rsi,8), %r12     # source row i+1
    leaq    (%rcx,%rsi,8), %r11     # destination row i
    leaq    -2(%rsi), %r8           # row counter: n - 2 rows

.Lrow:
    movq    $1, %r9                 # j = 1

    # vector part: j while j < rax, step 4
    cmpq    %rax, %r9
    jae     .Lscalar
.Lvec:
    vmovupd (%r10,%r9,8), %ymm0             # A[i][j]
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + A[i][j-1]
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     # + A[i][j+1]
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # + A[i+1][j]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # + A[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lvec

    # scalar part: j while j < n - 1
.Lscalar:
    cmpq    %r13, %r9
    jae     .Lrownext
.Lscal:
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    cmpq    %r13, %r9
    jb      .Lscal

.Lrownext:
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    addq    $-1, %r8
    jnz     .Lrow

    xchgq   %rdx, %rcx              # swap source and destination
    addq    $-1, %rdi
    jnz     .Lhalf

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
