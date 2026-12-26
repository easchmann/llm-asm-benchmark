    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq    $1, %rdi               # half-steps = 2*tsteps

    # stride = n*8
    movq    %rsi, %r13
    shlq    $3, %r13               # r13 = n*8

    # load 0.2
    vbroadcastsd .Lc0(%rip), %ymm15

    # limit n-1 (exclusive)
    leaq    -1(%rsi), %r12          # r12 = n-1

    # vector limit: 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax                # rax = vector limit

.Lhalf_step_loop:
    # Setup for row i=1
    # r10 = source row1 = src + n*8
    # rbx = source row0 = src
    # r12 = source row2 = src + 2*n*8
    # r11 = dest row1 = dst + n*8

    movq    %rdx, %r10
    addq    %r13, %r10              # row1
    movq    %rdx, %rbx              # row0
    movq    %r10, %r12
    addq    %r13, %r12              # row2
    movq    %rcx, %r11
    addq    %r13, %r11              # dest row1

    # row index
    movq    $1, %r8

.Lrow_loop:
    cmpq    %r12, %r8               # i < n-1
    jge     .Lswap

    # For this row:
    # r10 = &src[i][0], rbx=&src[i-1][0], r12=&src[i+1][0], r11=&dst[i][0]

    # Vector part
    movq    $1, %r9
    cmpq    %rax, %r9
    jge     .Lscalar

.Lvector_loop:
    cmpq    %rax, %r9
    jge     .Lscalar

    vmovupd (%r10,%r9,8), %ymm0
    vmovupd -8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvector_loop

.Lscalar:
    cmpq    %r12, %r9               # j < n-1
    jge     .Lrow_done

    movsd   (%r10,%r9,8), %xmm0
    movsd   -8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscalar

.Lrow_done:
    # Advance pointers by stride
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lswap:
    # swap source/dest
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_step_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lc0:
    .double 0.2
    .text
    .size jacobi2d, .-jacobi2d
