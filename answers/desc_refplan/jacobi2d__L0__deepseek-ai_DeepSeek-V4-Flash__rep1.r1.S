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

    # Scale tsteps by 2: each full iteration does two half-steps
    leaq    (%rdi,%rdi), %rdi

    # Load 0.2 into ymm15 (broadcast)
    vbroadcastsd .LC0(%rip), %ymm15

    # Row stride in bytes: 8*n, keep in r13
    movq    %rsi, %r13
    shlq    $3, %r13                   # r13 = 8*n

.Lhalf_loop:
    # rdx = source, rcx = dest
    # Set row pointers for row i=1:
    # r10 = source + 8*n   (current row)
    # rbx = source           (row i-1)
    # r12 = source + 16*n   (row i+1)
    # r11 = dest + 8*n      (destination current row)
    movq    %rdx, %rbx                 # rbx = source (row 0)
    movq    %rdx, %r10
    addq    %r13, %r10                 # r10 = source + 8*n
    movq    %rdx, %r12
    addq    %r13, %r12
    addq    %r13, %r12                 # r12 = source + 16*n
    movq    %rcx, %r11
    addq    %r13, %r11                 # r11 = dest + 8*n

    # r8 = i = 1
    movq    $1, %r8

    # rax = 1 + ((n-2) & -4)  -- vector end
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

.Lrow_loop:
    cmpq    %rsi, %r8
    jge     .Lrow_done

    # vector part: j from 1 to rax-1 step 4
    movq    $1, %r9
    cmpq    %rax, %r9
    jge     .Lscalar

.Lvector:
    # Load 4 doubles from centre, left, right, down, up
    vmovupd (%r10,%r9,8), %ymm0        # centre
    vmovupd -8(%r10,%r9,8), %ymm1      # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1       # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1        # down (row i+1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1        # up (row i-1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)        # store to dest

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector

.Lscalar:
    # scalar remainder
    cmpq    %rsi, %r9
    jge     .Lnext_row

.Lscalar_loop:
    movsd   (%r10,%r9,8), %xmm0        # centre
    movsd   -8(%r10,%r9,8), %xmm1      # left
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1       # right
    addsd   %xmm1, %xmm0
    movsd   (%r12,%r9,8), %xmm1        # down
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%r9,8), %xmm1        # up
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    cmpq    %rsi, %r9
    jl      .Lscalar_loop

.Lnext_row:
    # advance row pointers by stride
    addq    %r13, %rbx
    addq    %r13, %r10
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # Swap source and dest
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d
