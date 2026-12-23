.section .text
.global jacobi2d
.type jacobi2d, @function

jacobi2d:
    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = tsteps
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r10         # r10 = A
    movq    %rcx, %r11         # r11 = B

    # Precompute constants
    leaq    0(,%r9,8), %r12    # r12 = n * 8 (row stride in bytes)
    movq    %r12, %r13         # r13 = row_stride
    negq    %r12               # r12 = -row_stride

    vmovsd  .LC0(%rip), %xmm0  # load 0.2
    vbroadcastsd %xmm0, %ymm0  # ymm0 = 0.2 (4 lanes)

    testq   %r8, %r8
    jle     .Lend

.Ltloop:
    # -------------------------------------------------
    # First phase: compute B from A
    # -------------------------------------------------
    movq    %r9, %rax
    subq    $2, %rax           # rax = n-2 (interior columns count)
    testq   %rax, %rax
    jle     .Lphase1_done

    movq    %r10, %r14         # r14 = A base
    movq    %r11, %r15         # r15 = B base
    addq    %r13, %r14         # A + row_stride (i=1)
    addq    %r13, %r15         # B + row_stride (i=1)

    movq    $1, %rbx           # i = 1
.Li_loop1:
    # Vectorized columns (j = 1 to n-2, step 4)
    movq    %rax, %rcx         # rcx = n-2 columns remaining
    movq    %r14, %rsi         # rsi = A[i] row pointer
    movq    %r15, %rdi         # rdi = B[i] row pointer
    addq    $8, %rsi           # j=1 (skip j=0)
    addq    $8, %rdi

    shrq    $2, %rcx           # rcx = (n-2) / 4 (number of vector iterations)
    jz      .Lscalar_tail1

.Lvec_loop1:
    vmovupd (%rsi), %ymm1      # A[i][j]
    vmovupd -8(%rsi), %ymm2    # A[i][j-1]
    vmovupd 8(%rsi), %ymm3     # A[i][j+1]
    vmovupd (%rsi,%r13), %ymm4 # A[i+1][j]
    vmovupd (%rsi,%r12), %ymm5 # A[i-1][j]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)      # B[i][j..j+3]

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lvec_loop1

.Lscalar_tail1:
    # Scalar tail for remaining columns (j = vector_end to n-2)
    movq    %rax, %rcx         # n-2 columns total
    andq    $3, %rcx           # remaining columns (0-3)
    jz      .Lnext_row1

    # rsi, rdi already at correct position after vector loop
.Lscalar_loop1:
    vmovsd  (%rsi), %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1
    vaddsd  (%rsi,%r13), %xmm1, %xmm1
    vaddsd  (%rsi,%r12), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Lscalar_loop1

.Lnext_row1:
    addq    %r13, %r14         # next row A
    addq    %r13, %r15         # next row B
    incq    %rbx
    cmpq    %r9, %rbx
    jl      .Li_loop1          # i < n-1 (i <= n-2)

.Lphase1_done:
    # -------------------------------------------------
    # Second phase: compute A from B
    # -------------------------------------------------
    movq    %r9, %rax
    subq    $2, %rax           # rax = n-2
    testq   %rax, %rax
    jle     .Lphase2_done

    movq    %r11, %r14         # r14 = B base
    movq    %r10, %r15         # r15 = A base
    addq    %r13, %r14         # B + row_stride (i=1)
    addq    %r13, %r15         # A + row_stride (i=1)

    movq    $1, %rbx           # i = 1
.Li_loop2:
    movq    %rax, %rcx
    movq    %r14, %rsi
    movq    %r15, %rdi
    addq    $8, %rsi
    addq    $8, %rdi

    shrq    $2, %rcx
    jz      .Lscalar_tail2

.Lvec_loop2:
    vmovupd (%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd (%rsi,%r13), %ymm4
    vmovupd (%rsi,%r12), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lvec_loop2

.Lscalar_tail2:
    movq    %rax, %rcx
    andq    $3, %rcx
    jz      .Lnext_row2

.Lscalar_loop2:
    vmovsd  (%rsi), %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1
    vaddsd  (%rsi,%r13), %xmm1, %xmm1
    vaddsd  (%rsi,%r12), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Lscalar_loop2

.Lnext_row2:
    addq    %r13, %r14
    addq    %r13, %r15
    incq    %rbx
    cmpq    %r9, %rbx
    jl      .Li_loop2

.Lphase2_done:
    decq    %r8
    jne     .Ltloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.size jacobi2d, .Lend - jacobi2d
