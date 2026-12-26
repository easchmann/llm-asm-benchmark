    .section .rodata
    .align 8
.Lc_0125:
    .quad   0x3FC0000000000000    # 0.125

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %rax

    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    movq    %rdi, %rbx            # rbx = tsteps
    movq    %rsi, %r12            # r12 = n
    movq    %r12, %r13
    decq    %r13                  # r13 = n-1 (loop limit)
    movq    %r12, %r14
    shlq    $3, %r14              # r14 = n*8 (byte stride, j-dim)
    movq    %r12, %rax
    imulq   %r12, %rax            # rax = n*n
    shlq    $3, %rax              # rax = n*n*8
    movq    %rax, %r15            # r15 = n^2*8 (byte stride, i-dim)

.Ltsteps:
    # ============ Phase 1: B[i][j][k] = f(A) ============
    movq    $1, %r8
.Li_p1:
    movq    $1, %r9
.Lj_p1:
    # byte offset of (i, j, 1)
    movq    %r8, %rax
    imulq   %r15, %rax            # rax = i * n^2 * 8
    movq    %r9, %r11
    imulq   %r14, %r11            # r11 = j * n * 8
    addq    %rax, %r11            # r11 = (i,j,0) offset
    addq    $8, %r11              # r11 = (i,j,1) offset

    movq    $1, %r10
.Lk_p1:
    # Load 7 values from A (%rdx)
    movsd   0(%rdx,%r11), %xmm0       # center:  A[i][j][k]
    movsd   8(%rdx,%r11), %xmm1       # front:   A[i][j][k+1]
    movsd   -8(%rdx,%r11), %xmm2      # back:    A[i][j][k-1]

    leaq    (%r11,%r14), %rax         # (i, j+1, k)
    movsd   0(%rdx,%rax), %xmm3       # up

    movq    %r11, %rax
    subq    %r14, %rax                # (i, j-1, k)
    movsd   0(%rdx,%rax), %xmm4       # down

    movq    %r11, %rax
    addq    %r15, %rax                # (i+1, j, k)
    movsd   0(%rdx,%rax), %xmm5       # right

    movq    %r11, %rax
    subq    %r15, %rax                # (i-1, j, k)
    movsd   0(%rdx,%rax), %xmm6       # left

    # result = 0.125 * (2*center + right + left + up + down + front + back)
    addsd   %xmm5, %xmm6              # right + left
    addsd   %xmm3, %xmm4              # up + down
    addsd   %xmm1, %xmm2              # front + back
    addsd   %xmm4, %xmm6
    addsd   %xmm2, %xmm6              # 6 neighbors
    addsd   %xmm0, %xmm6              # + center
    addsd   %xmm0, %xmm6              # + center => 2*center + 6 neighbors
    mulsd   .Lc_0125(%rip), %xmm6     # * 0.125

    movsd   %xmm6, 0(%rcx,%r11)       # store to B

    addq    $8, %r11
    incq    %r10
    cmpq    %r13, %r10
    jl      .Lk_p1

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lj_p1

    incq    %r8
    cmpq    %r13, %r8
    jl      .Li_p1

    # ============ Phase 2: A[i][j][k] = f(B) ============
    movq    $1, %r8
.Li_p2:
    movq    $1, %r9
.Lj_p2:
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    %r9, %r11
    imulq   %r14, %r11
    addq    %rax, %r11
    addq    $8, %r11

    movq    $1, %r10
.Lk_p2:
    movsd   0(%rcx,%r11), %xmm0       # center:  B[i][j][k]
    movsd   8(%rcx,%r11), %xmm1       # front
    movsd   -8(%rcx,%r11), %xmm2      # back

    leaq    (%r11,%r14), %rax
    movsd   0(%rcx,%rax), %xmm3       # up

    movq    %r11, %rax
    subq    %r14, %rax
    movsd   0(%rcx,%rax), %xmm4       # down

    movq    %r11, %rax
    addq    %r15, %rax
    movsd   0(%rcx,%rax), %xmm5       # right

    movq    %r11, %rax
    subq    %r15, %rax
    movsd   0(%rcx,%rax), %xmm6       # left

    addsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm2
    addsd   %xmm4, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm0, %xmm6
    addsd   %xmm0, %xmm6
    mulsd   .Lc_0125(%rip), %xmm6

    movsd   %xmm6, 0(%rdx,%r11)       # store to A

    addq    $8, %r11
    incq    %r10
    cmpq    %r13, %r10
    jl      .Lk_p2

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lj_p2

    incq    %r8
    cmpq    %r13, %r8
    jl      .Li_p2

    decq    %rbx
    jne     .Ltsteps

    popq    %rax
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
