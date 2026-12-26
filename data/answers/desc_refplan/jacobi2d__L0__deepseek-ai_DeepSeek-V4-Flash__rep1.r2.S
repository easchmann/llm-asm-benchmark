    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
.LC0:
    .double 0.2
    .text

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # scale tsteps by 2 for half-steps
    leaq    (%rdi,%rdi), %rdi

    # broadcast 0.2
    vbroadcastsd .LC0(%rip), %ymm15

    # stride = 8*n
    movq    %rsi, %r13
    shlq    $3, %r13

.Lhalf_loop:
    # source = rdx, dest = rcx
    # setup for row i=1:
    # r10 = source + stride      (current source row)
    # rbx = source               (source row i-1)
    # r12 = source + 2*stride    (source row i+1)
    # r11 = dest + stride        (destination row)
    movq    %rdx, %rbx
    movq    %rdx, %r10
    addq    %r13, %r10
    movq    %rdx, %r12
    addq    %r13, %r12
    addq    %r13, %r12
    movq    %rcx, %r11
    addq    %r13, %r11

    # i = 1
    movq    $1, %r8

    # vector end boundary: rax = 1 + ((n-2) & ~3)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

.Lrow_loop:
    cmpq    %rsi, %r8
    jge     .Lrow_done

    # vector loop
    movq    $1, %r9
    cmpq    %rax, %r9
    jge     .Lscalar

.Lvector:
    vmovupd (%r10,%r9,8), %ymm0        # centre
    vmovupd -8(%r10,%r9,8), %ymm1      # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1       # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1        # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1        # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector

.Lscalar:
    cmpq    %rsi, %r9
    jge     .Lnext_row

.Lscalar_loop:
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
    cmpq    %rsi, %r9
    jl      .Lscalar_loop

.Lnext_row:
    addq    %r13, %rbx
    addq    %r13, %r10
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # swap source/dest
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d
