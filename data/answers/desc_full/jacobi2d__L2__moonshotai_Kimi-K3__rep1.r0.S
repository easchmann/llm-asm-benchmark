    .text
    .globl jacobi2d
    .type jacobi2d, @function
# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each time step: interior B = 0.2*stencil(A), then interior A = 0.2*stencil(B).
# Elements summed in the order: center, west, east, south, north (matches C source).
# Inner j loop is 4-wide AVX; remainder handled with scalar SSE2.
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r14
    shlq    $3, %r14                # r14 = row stride in bytes (8*n)
    leaq    -1(%rsi), %r15          # r15 = n-1: interior i,j satisfy 1 <= i,j <= n-2  (<=> < n-1)
    leaq    -5(%rsi), %r13          # r13 = n-5: largest j that may start a 4-wide vector (j+3 <= n-2)
    vbroadcastsd .LC02(%rip), %ymm4 # ymm4 = {0.2, 0.2, 0.2, 0.2}

    xorl    %r8d, %r8d              # t = 0
.Ltloop:
    # ---------------- pass 1: B(i,j) = 0.2 * stencil(A) ----------------
    movq    %rdx, %rbx              # rbx = &A[i-1][0]  (north row)
    leaq    (%rdx,%r14), %r11       # r11 = &A[i][0]    (center row)
    leaq    (%rdx,%r14,2), %rbp     # rbp = &A[i+1][0]  (south row)
    leaq    (%rcx,%r14), %r12       # r12 = &B[i][0]    (destination)
    movl    $1, %r9d                # i = 1
.Lp1row:
    movl    $1, %r10d               # j = 1
    cmpq    %r13, %r10
    jg      .Lp1tail
.Lp1vec:                            # 4 columns at a time: j..j+3
    vmovupd (%r11,%r10,8), %ymm0    # A[i][j]
    vaddpd  -8(%r11,%r10,8), %ymm0, %ymm0   # + A[i][j-1]
    vaddpd   8(%r11,%r10,8), %ymm0, %ymm0   # + A[i][j+1]
    vaddpd  (%rbp,%r10,8), %ymm0, %ymm0     # + A[i+1][j]
    vaddpd  (%rbx,%r10,8), %ymm0, %ymm0     # + A[i-1][j]
    vmulpd  %ymm4, %ymm0, %ymm0             # * 0.2
    vmovupd %ymm0, (%r12,%r10,8)            # -> B[i][j]
    addq    $4, %r10
    cmpq    %r13, %r10
    jle     .Lp1vec
.Lp1tail:
    cmpq    %r15, %r10
    jge     .Lp1next
.Lp1scal:                           # remaining columns, one at a time
    movsd   (%r11,%r10,8), %xmm0
    addsd   -8(%r11,%r10,8), %xmm0
    addsd    8(%r11,%r10,8), %xmm0
    addsd   (%rbp,%r10,8), %xmm0
    addsd   (%rbx,%r10,8), %xmm0
    mulsd   .LC02(%rip), %xmm0
    movsd   %xmm0, (%r12,%r10,8)
    incq    %r10
    cmpq    %r15, %r10
    jl      .Lp1scal
.Lp1next:
    addq    %r14, %rbx
    addq    %r14, %r11
    addq    %r14, %rbp
    addq    %r14, %r12
    incq    %r9
    cmpq    %r15, %r9
    jl      .Lp1row

    # ---------------- pass 2: A(i,j) = 0.2 * stencil(B) ----------------
    movq    %rcx, %rbx              # rbx = &B[i-1][0]
    leaq    (%rcx,%r14), %r11       # r11 = &B[i][0]
    leaq    (%rcx,%r14,2), %rbp     # rbp = &B[i+1][0]
    leaq    (%rdx,%r14), %r12       # r12 = &A[i][0]    (destination)
    movl    $1, %r9d                # i = 1
.Lp2row:
    movl    $1, %r10d               # j = 1
    cmpq    %r13, %r10
    jg      .Lp2tail
.Lp2vec:
    vmovupd (%r11,%r10,8), %ymm0    # B[i][j]
    vaddpd  -8(%r11,%r10,8), %ymm0, %ymm0   # + B[i][j-1]
    vaddpd   8(%r11,%r10,8), %ymm0, %ymm0   # + B[i][j+1]
    vaddpd  (%rbp,%r10,8), %ymm0, %ymm0     # + B[i+1][j]
    vaddpd  (%rbx,%r10,8), %ymm0, %ymm0     # + B[i-1][j]
    vmulpd  %ymm4, %ymm0, %ymm0             # * 0.2
    vmovupd %ymm0, (%r12,%r10,8)            # -> A[i][j]
    addq    $4, %r10
    cmpq    %r13, %r10
    jle     .Lp2vec
.Lp2tail:
    cmpq    %r15, %r10
    jge     .Lp2next
.Lp2scal:
    movsd   (%r11,%r10,8), %xmm0
    addsd   -8(%r11,%r10,8), %xmm0
    addsd    8(%r11,%r10,8), %xmm0
    addsd   (%rbp,%r10,8), %xmm0
    addsd   (%rbx,%r10,8), %xmm0
    mulsd   .LC02(%rip), %xmm0
    movsd   %xmm0, (%r12,%r10,8)
    incq    %r10
    cmpq    %r15, %r10
    jl      .Lp2scal
.Lp2next:
    addq    %r14, %rbx
    addq    %r14, %r11
    addq    %r14, %rbp
    addq    %r14, %r12
    incq    %r9
    cmpq    %r15, %r9
    jl      .Lp2row

    incq    %r8                     # t++
    cmpq    %rdi, %r8
    jl      .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
