    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text

jacobi2d:
    pushq   %rbx
    pushq   %r12

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Half-step count = 2 * tsteps
    leaq    (%rdi, %rdi), %rdi   # rdi = 2 * tsteps

    # Load 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # r8 = row index i (will be set inside)

    # Main loop over half-steps
.Lstep_loop:
    # Setup row pointers for first iteration (row 1)
    # source = rdx + 8 * n   (row 1)
    # dest   = rcx + 8 * n
    movq    %rdx, %r10         # r10 = source row i
    movq    %rdx, %rbx         # rbx = source row i-1
    movq    %rdx, %r12         # r12 = source row i+1

    # r10 += 8*n -> row 1
    movq    %rsi, %rax
    shlq    $3, %rax           # rax = 8*n
    addq    %rax, %r10         # r10 = source row 1
    movq    %r10, %r11         # r11 = dest row 1
    addq    %rax, %r11         # but dest is B initially, so use r11 later; here r11 = r10 + 8*n? We'll fix.

    # Actually: dest row 1 = rcx + 8*n
    movq    %rcx, %r11
    addq    %rax, %r11

    # r12 = source row i+1 initially = row 2 = rdx + 16*n
    movq    %rdx, %r12
    shlq    $4, %rax           # 16*n in rax (temporarily)
    addq    %rax, %r12

    # rbx = source row 0 = rdx
    # r10 = source row 1 = rdx + 8*n
    # r12 = source row 2 = rdx + 16*n
    # r11 = dest row 1 = rcx + 8*n

    # r8 = 1 (row index)
    movl    $1, %r8d

    # Compute end for vector part: rax = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax           # n-2
    andq    $-4, %rax
    addq    $1, %rax           # rax = 1 + ((n-2) & -4)

    # n-1 is the limit for scalar part (j < n-1)

.Lrow_loop:
    cmpq    %rsi, %r8
    jge     .Lrow_done         # if i >= n-1, done rows

    # vector part: j = 1 while j < rax
    movl    $1, %r9d
    cmpq    %rax, %r9
    jge     .Lscalar_start

.Lvector_loop:
    # Load centre, left, right, up, down and combine
    vmovupd (%r10,%r9,8), %ymm0      # centre
    vmovupd -8(%r10,%r9,8), %ymm1    # left (j-1) — but careful: %r9 is 1-based index, offset -8 correct
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1     # right (j+1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1      # down (i+1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1      # up (i-1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_start:
    # scalar part: j from rax while j < n-1
.Lscalar_loop:
    cmpq    %rsi, %r9
    jge     .Lrow_advance       # j >= n-1 -> done row

    # Load scalar values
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
    jmp     .Lscalar_loop

.Lrow_advance:
    # advance pointers by 8*n
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    addq    %rax, %rbx
    addq    %rax, %r12
    addq    %rax, %r11
    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    # swap A and B
    xchgq   %rdx, %rcx

    # decrement half-step counter
    decq    %rdi
    jnz     .Lstep_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
