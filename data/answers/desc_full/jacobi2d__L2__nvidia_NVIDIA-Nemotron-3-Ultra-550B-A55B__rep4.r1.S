.section .rodata
.align 32
const_0_2:
    .quad 0x3fc999999999999a          # 0.2 as double

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r14                # tsteps
    movq    %rsi, %r13                # n
    movq    %rdx, %r12                # A base
    movq    %rcx, %r11                # B base

    # stride = n * 8 (bytes per row)
    movq    %r13, %r10
    salq    $3, %r10                  # r10 = stride

    # Broadcast 0.2 to all lanes of ymm0
    vbroadcastsd const_0_2(%rip), %ymm0

    # Outer loop over tsteps
    testq   %r14, %r14
    jle     .Lend_tsteps
.Ltsteps_loop:

    # ------------------------------------------------------------
    # First sub-step: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    # ------------------------------------------------------------
    movq    $1, %rbp                  # i = 1
    movq    %r13, %rax
    subq    $2, %rax                  # n-2
    cmpq    %rax, %rbp
    jg      .Lafter_first_substep

.Lrow_loop1:
    # Row pointers for A
    movq    %rbp, %rax
    imulq   %r10, %rax                # i * stride
    leaq    (%r12,%rax), %rsi         # rsi = A + i*stride (current row)
    leaq    (%r11,%rax), %rdi         # rdi = B + i*stride (destination row)
    leaq    (%rsi,%r10), %r9          # r9 = A + (i+1)*stride (down row)
    movq    %rsi, %r8
    subq    %r10, %r8                 # r8 = A + (i-1)*stride (up row)

    # Vectorized column loop (j = 1 .. n-5 step 4)
    movq    $1, %rbx                  # j = 1
    movq    %r13, %rax
    subq    $5, %rax                  # n-5
    cmpq    %rax, %rbx
    jg      .Lremainder1

.Lvec_loop1:
    vmovupd (%rsi,%rbx,8), %ymm1      # center: A[i][j..j+3]
    vmovupd -8(%rsi,%rbx,8), %ymm2    # left:   A[i][j-1..j+2]
    vmovupd 8(%rsi,%rbx,8), %ymm3     # right:  A[i][j+1..j+4]
    vmovupd (%r8,%rbx,8), %ymm4       # up:     A[i-1][j..j+3]
    vmovupd (%r9,%rbx,8), %ymm5       # down:   A[i+1][j..j+3]

    vaddpd  %ymm2, %ymm1, %ymm6       # center + left
    vaddpd  %ymm3, %ymm6, %ymm6       # + right
    vaddpd  %ymm4, %ymm6, %ymm6       # + up
    vaddpd  %ymm5, %ymm6, %ymm6       # + down

    vmulpd  %ymm0, %ymm6, %ymm6       # * 0.2

    vmovupd %ymm6, (%rdi,%rbx,8)      # store to B[i][j..j+3]

    addq    $4, %rbx
    cmpq    %rax, %rbx
    jle     .Lvec_loop1

.Lremainder1:
    # Scalar remainder for columns j .. n-2
    movq    %r13, %rcx
    subq    $2, %rcx                  # n-2
    cmpq    %rcx, %rbx
    jg      .Lnext_row1

.Lscalar_loop1:
    vmovsd  (%rsi,%rbx,8), %xmm1      # center
    vmovsd  -8(%rsi,%rbx,8), %xmm2    # left
    vmovsd  8(%rsi,%rbx,8), %xmm3     # right
    vmovsd  (%r8,%rbx,8), %xmm4       # up
    vmovsd  (%r9,%rbx,8), %xmm5       # down

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6       # xmm0 holds 0.2 in low lane
    vmovsd  %xmm6, (%rdi,%rbx,8)

    incq    %rbx
    cmpq    %rcx, %rbx
    jle     .Lscalar_loop1

.Lnext_row1:
    incq    %rbp
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rbp
    jle     .Lrow_loop1

.Lafter_first_substep:

    # ------------------------------------------------------------
    # Second sub-step: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
    # ------------------------------------------------------------
    movq    $1, %rbp                  # i = 1
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rbp
    jg      .Lend_tsteps_loop

.Lrow_loop2:
    # Row pointers for B
    movq    %rbp, %rax
    imulq   %r10, %rax
    leaq    (%r11,%rax), %rsi         # rsi = B + i*stride (current row)
    leaq    (%r12,%rax), %rdi         # rdi = A + i*stride (destination row)
    leaq    (%rsi,%r10), %r9          # r9 = B + (i+1)*stride (down row)
    movq    %rsi, %r8
    subq    %r10, %r8                 # r8 = B + (i-1)*stride (up row)

    movq    $1, %rbx                  # j = 1
    movq    %r13, %rax
    subq    $5, %rax                  # n-5
    cmpq    %rax, %rbx
    jg      .Lremainder2

.Lvec_loop2:
    vmovupd (%rsi,%rbx,8), %ymm1
    vmovupd -8(%rsi,%rbx,8), %ymm2
    vmovupd 8(%rsi,%rbx,8), %ymm3
    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd (%r9,%rbx,8), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmulpd  %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%rdi,%rbx,8)

    addq    $4, %rbx
    cmpq    %rax, %rbx
    jle     .Lvec_loop2

.Lremainder2:
    movq    %r13, %rcx
    subq    $2, %rcx                  # n-2
    cmpq    %rcx, %rbx
    jg      .Lnext_row2

.Lscalar_loop2:
    vmovsd  (%rsi,%rbx,8), %xmm1
    vmovsd  -8(%rsi,%rbx,8), %xmm2
    vmovsd  8(%rsi,%rbx,8), %xmm3
    vmovsd  (%r8,%rbx,8), %xmm4
    vmovsd  (%r9,%rbx,8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdi,%rbx,8)

    incq    %rbx
    cmpq    %rcx, %rbx
    jle     .Lscalar_loop2

.Lnext_row2:
    incq    %rbp
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rbp
    jle     .Lrow_loop2

.Lend_tsteps_loop:
    decq    %r14
    jnz     .Ltsteps_loop

.Lend_tsteps:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
