    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $8, %rsp          # stack alignment

    # Save original pointers in callee-saved regs
    movq    %rdx, %r14        # r14 = original A
    movq    %rcx, %r15        # r15 = original B

    # n^2 in r8, n^3 in r9
    movq    %rsi, %r8
    imulq   %rsi, %r8         # r8 = n*n
    movq    %r8, %r9
    imulq   %rsi, %r9         # r9 = n^3

    # We'll use:
    # r10 = inner loop counter (i index)
    # r11 = j index
    # r12 = k index
    # r13 = offset
    # rbx = temporary

    # Outer loop over tsteps
    movq    %rdi, %rbp        # rbp = remaining tsteps
.outer_loop:
    testq   %rbp, %rbp
    jz      .done

    # --- First pass: B <- f(A) ---
    movq    %r14, %rdx        # rdx = A
    movq    %r15, %rcx        # rcx = B
    xorl    %r10d, %r10d      # i = 0
.loop_i1:
    cmpq    %rsi, %r10
    jge     .end_i1
    xorl    %r11d, %r11d      # j = 0
.loop_j1:
    cmpq    %rsi, %r11
    jge     .end_j1
    xorl    %r12d, %r12d      # k = 0
.loop_k1:
    cmpq    %rsi, %r12
    jge     .end_k1

    # Compute offset = (i*n + j)*n + k
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    imulq   %rsi, %rax
    addq    %r12, %rax        # rax = offset

    # Check interior: 1 <= i,j,k <= n-2
    cmpq    $1, %r10
    jl      .skip1
    cmpq    $1, %r11
    jl      .skip1
    cmpq    $1, %r12
    jl      .skip1
    movq    %rsi, %rbx
    subq    $2, %rbx          # rbx = n-2
    cmpq    %rbx, %r10
    jg      .skip1
    cmpq    %rbx, %r11
    jg      .skip1
    cmpq    %rbx, %r12
    jg      .skip1

    # Compute B[offset] = A[offset] + 0.125*(sum of three second differences)
    movsd   (%rdx,%rax,8), %xmm0   # A[offset]
    # xmm0 = A[i][j][k]

    # 1st term: A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
    movq    %rax, %rbx
    addq    %r8, %rbx             # offset + n^2
    movsd   (%rdx,%rbx,8), %xmm1  # A[i+1]
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2          # 2*A
    subsd   %xmm2, %xmm1          # A[i+1] - 2*A
    movq    %rax, %rbx
    subq    %r8, %rbx             # offset - n^2
    addsd   (%rdx,%rbx,8), %xmm1  # + A[i-1]

    # 2nd term: A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
    movq    %rax, %rbx
    addq    %rsi, %rbx            # offset + n
    movsd   (%rdx,%rbx,8), %xmm3  # A[i][j+1]
    movsd   %xmm0, %xmm4
    addsd   %xmm0, %xmm4          # 2*A
    subsd   %xmm4, %xmm3          # A[i][j+1] - 2*A
    movq    %rax, %rbx
    subq    %rsi, %rbx            # offset - n
    addsd   (%rdx,%rbx,8), %xmm3  # + A[i][j-1]

    # 3rd term: A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    movq    %rax, %rbx
    addq    $1, %rbx              # offset + 1
    movsd   (%rdx,%rbx,8), %xmm5  # A[i][j][k+1]
    movsd   %xmm0, %xmm6
    addsd   %xmm0, %xmm6          # 2*A
    subsd   %xmm6, %xmm5          # A[i][j][k+1] - 2*A
    movq    %rax, %rbx
    subq    $1, %rbx              # offset - 1
    addsd   (%rdx,%rbx,8), %xmm5  # + A[i][j][k-1]

    # Sum the three terms and multiply by 0.125
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   .LC1(%rip), %xmm1     # * 0.125

    # B[offset] = A[offset] + sum
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)

.skip1:
    incq    %r12
    jmp     .loop_k1
.end_k1:
    incq    %r11
    jmp     .loop_j1
.end_j1:
    incq    %r10
    jmp     .loop_i1
.end_i1:

    # --- Second pass: A <- f(B) ---
    movq    %r15, %rdx        # rdx = B (now input)
    movq    %r14, %rcx        # rcx = A (now output)
    xorl    %r10d, %r10d      # i = 0
.loop_i2:
    cmpq    %rsi, %r10
    jge     .end_i2
    xorl    %r11d, %r11d      # j = 0
.loop_j2:
    cmpq    %rsi, %r11
    jge     .end_j2
    xorl    %r12d, %r12d      # k = 0
.loop_k2:
    cmpq    %rsi, %r12
    jge     .end_k2

    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    imulq   %rsi, %rax
    addq    %r12, %rax        # offset

    cmpq    $1, %r10
    jl      .skip2
    cmpq    $1, %r11
    jl      .skip2
    cmpq    $1, %r12
    jl      .skip2
    movq    %rsi, %rbx
    subq    $2, %rbx
    cmpq    %rbx, %r10
    jg      .skip2
    cmpq    %rbx, %r11
    jg      .skip2
    cmpq    %rbx, %r12
    jg      .skip2

    movsd   (%rdx,%rax,8), %xmm0   # B[offset]

    # 1st term
    movq    %rax, %rbx
    addq    %r8, %rbx
    movsd   (%rdx,%rbx,8), %xmm1
    movsd   %xmm0, %xmm2
    addsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movq    %rax, %rbx
    subq    %r8, %rbx
    addsd   (%rdx,%rbx,8), %xmm1

    # 2nd term
    movq    %rax, %rbx
    addq    %rsi, %rbx
    movsd   (%rdx,%rbx,8), %xmm3
    movsd   %xmm0, %xmm4
    addsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3
    movq    %rax, %rbx
    subq    %rsi, %rbx
    addsd   (%rdx,%rbx,8), %xmm3

    # 3rd term
    movq    %rax, %rbx
    addq    $1, %rbx
    movsd   (%rdx,%rbx,8), %xmm5
    movsd   %xmm0, %xmm6
    addsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movq    %rax, %rbx
    subq    $1, %rbx
    addsd   (%rdx,%rbx,8), %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   .LC1(%rip), %xmm1

    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)

.skip2:
    incq    %r12
    jmp     .loop_k2
.end_k2:
    incq    %r11
    jmp     .loop_j2
.end_j2:
    incq    %r10
    jmp     .loop_i2
.end_i2:

    decq    %rbp
    jmp     .outer_loop

.done:
    addq    $8, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC1:   .double 0.125
    .size heat3d, .-heat3d
