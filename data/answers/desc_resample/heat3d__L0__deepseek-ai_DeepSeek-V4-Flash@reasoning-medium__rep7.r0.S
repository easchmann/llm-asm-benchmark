    .section .rodata
    .align 8
.LC0:
    .double 0.125
    .align 8
.LC1:
    .double 2.0

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          # space for locals
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12         # tsteps
    movq    %rsi, %r13         # n
    movq    %rdx, %r14         # A
    movq    %rcx, %r15         # B

    # Compute constants
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, -8(%rbp)     # n-2

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, -16(%rbp)    # n * 8 (bytes per row step)

    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, -24(%rbp)    # n^2

    shlq    $3, %rax
    movq    %rax, -32(%rbp)    # n^2 * 8

    # Outer loop over tsteps
    movq    $0, %r8
.Lt_loop:
    cmpq    %r12, %r8
    jge     .Lt_end

    # --- Phase 1: B = f(A) ---
    movq    $1, %r9            # i = 1
.Li_loop1:
    cmpq    -8(%rbp), %r9
    jg      .Lend_i_loop1

    movq    $1, %r10           # j = 1
.Lj_loop1:
    cmpq    -8(%rbp), %r10
    jg      .Lend_j_loop1

    # Compute offset for (i,j,0) in bytes: (i*n^2 + j*n)*8
    movq    %r9, %rax
    imulq   -24(%rbp), %rax    # i*n^2
    movq    %r10, %rcx
    imulq   %r13, %rcx         # j*n
    addq    %rcx, %rax
    shlq    $3, %rax           # byte offset

    # rsi = &A[i][j][0], rdi = &B[i][j][0]
    leaq    (%r14,%rax), %rsi
    leaq    (%r15,%rax), %rdi

    movq    $1, %r11           # k = 1
.Lk_loop1:
    cmpq    -8(%rbp), %r11
    jg      .Lend_k_loop1

    movq    %r11, %rcx
    shlq    $3, %rcx           # k*8

    # Load A values
    movsd   (%rsi,%rcx), %xmm0     # center A[i][j][k]
    movq    -32(%rbp), %rax        # n^2*8
    movq    %rsi, %rdx
    addq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm1     # up A[i+1][j][k]
    movq    %rsi, %rdx
    subq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm2     # down A[i-1][j][k]

    movq    -16(%rbp), %rax        # n*8
    movq    %rsi, %rdx
    addq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm3     # j+1 A[i][j+1][k]
    movq    %rsi, %rdx
    subq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm4     # j-1 A[i][j-1][k]

    movsd   8(%rsi,%rcx), %xmm5    # k+1 A[i][j][k+1]
    movsd   -8(%rsi,%rcx), %xmm6   # k-1 A[i][j][k-1]

    # Compute B value
    movsd   .LC0(%rip), %xmm7
    movsd   .LC1(%rip), %xmm8

    # term1 = up - 2*center + down
    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm1, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm2, %xmm10

    # term2 = jp - 2*center + jm
    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm3, %xmm11
    subsd   %xmm9, %xmm11
    addsd   %xmm4, %xmm11

    # term3 = kp - 2*center + km
    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm5, %xmm12
    subsd   %xmm9, %xmm12
    addsd   %xmm6, %xmm12

    addsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm0, %xmm12

    movsd   %xmm12, (%rdi,%rcx)    # store to B

    incq    %r11
    jmp     .Lk_loop1
.Lend_k_loop1:

    incq    %r10
    jmp     .Lj_loop1
.Lend_j_loop1:

    incq    %r9
    jmp     .Li_loop1
.Lend_i_loop1:

    # --- Phase 2: A = f(B) ---
    movq    $1, %r9
.Li_loop2:
    cmpq    -8(%rbp), %r9
    jg      .Lend_i_loop2

    movq    $1, %r10
.Lj_loop2:
    cmpq    -8(%rbp), %r10
    jg      .Lend_j_loop2

    movq    %r9, %rax
    imulq   -24(%rbp), %rax
    movq    %r10, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %rax
    shlq    $3, %rax

    # rsi = &B[i][j][0], rdi = &A[i][j][0]
    leaq    (%r15,%rax), %rsi
    leaq    (%r14,%rax), %rdi

    movq    $1, %r11
.Lk_loop2:
    cmpq    -8(%rbp), %r11
    jg      .Lend_k_loop2

    movq    %r11, %rcx
    shlq    $3, %rcx

    # Load B values
    movsd   (%rsi,%rcx), %xmm0
    movq    -32(%rbp), %rax
    movq    %rsi, %rdx
    addq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm1
    movq    %rsi, %rdx
    subq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm2

    movq    -16(%rbp), %rax
    movq    %rsi, %rdx
    addq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm3
    movq    %rsi, %rdx
    subq    %rax, %rdx
    movsd   (%rdx,%rcx), %xmm4

    movsd   8(%rsi,%rcx), %xmm5
    movsd   -8(%rsi,%rcx), %xmm6

    # Same computation as above
    movsd   .LC0(%rip), %xmm7
    movsd   .LC1(%rip), %xmm8

    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm1, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm2, %xmm10

    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm3, %xmm11
    subsd   %xmm9, %xmm11
    addsd   %xmm4, %xmm11

    movsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   %xmm5, %xmm12
    subsd   %xmm9, %xmm12
    addsd   %xmm6, %xmm12

    addsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm0, %xmm12

    movsd   %xmm12, (%rdi,%rcx)

    incq    %r11
    jmp     .Lk_loop2
.Lend_k_loop2:

    incq    %r10
    jmp     .Lj_loop2
.Lend_j_loop2:

    incq    %r9
    jmp     .Li_loop2
.Lend_i_loop2:

    incq    %r8
    jmp     .Lt_loop
.Lt_end:

    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size heat3d, .-heat3d
