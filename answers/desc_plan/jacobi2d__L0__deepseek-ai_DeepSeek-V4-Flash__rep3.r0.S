.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack for safety

    # Save arguments in callee-saved regs
    movq    %rdi, %r13              # tsteps
    movq    %rsi, %r12              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # B

    # Quick guards
    cmpq    $3, %r12
    jl      .Ldone
    cmpq    $1, %r13
    jl      .Ldone

    # row_bytes = n * 8
    leaq    (%r12,%r12,8), %rax     # 9*n
    subq    %r12, %rax              # 8*n
    movq    %rax, %rbp              # rbp = row_bytes

    # Broadcast 0.2 into ymm15 once (for vector ops)
    movq    $0x3FC999999999999A, %rax
    movq    %rax, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm15

    # Scalar 0.2 for remainder (in xmm15 lower)
    vmovsd  %xmm15, %xmm15, %xmm15

    # Outer tsteps loop
.Ltloop:
    # ---------- Pass 1: A -> B ----------
    movq    $1, %rbx                # i = 1
.Lrowloop1:
    cmpq    %r12, %rbx
    jge     .Lrowdone1              # i >= n -> done

    # compute row pointers for A
    movq    %r14, %r8               # base A
    movq    %rbx, %rax
    imulq   %rbp, %rax              # i * row_bytes
    addq    %rax, %r8               # r8 = A + i*row_bytes
    movq    %r8, %r9
    subq    %rbp, %r9               # r9 = A + (i-1)*row_bytes
    movq    %r8, %r10
    addq    %rbp, %r10              # r10 = A + (i+1)*row_bytes

    # column loop: j = 1 .. n-2
    movq    $1, %rcx                # j = 1
    leaq    -1(%r12), %r11          # n-1 limit (exclusive final j)
    leaq    -2(%r12), %rdx          # n-2 (last interior col)

    # vector part: while j+8 <= n-1  =>  j <= n-9
    leaq    -8(%r12), %rax          # n-8
    cmpq    %rax, %rcx
    jg      .Lscalar1               # if j > n-8, skip vector

.Lvector1:
    # load 5 rows from A, compute B
    vmovupd (%r8,%rcx,8), %ymm0     # A[i][j..j+7]
    vmovupd -8(%r8,%rcx,8), %ymm1   # A[i][j-1..j+6]
    vmovupd 8(%r8,%rcx,8), %ymm2    # A[i][j+1..j+8]
    vmovupd (%r10,%rcx,8), %ymm3    # A[i+1][j..j+7]
    vmovupd (%r9,%rcx,8), %ymm4     # A[i-1][j..j+7]

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm8
    vmulpd  %ymm15, %ymm8, %ymm9

    movq    %r15, %rsi              # B base
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %rsi              # B + i*row_bytes
    vmovupd %ymm9, (%rsi,%rcx,8)    # B[i][j..j+7]

    addq    $8, %rcx
    cmpq    %rax, %rcx              # careful: rax overwritten? fixed below
    # fix: recompute limit
    leaq    -8(%r12), %rax          # n-8
    cmpq    %rax, %rcx
    jle     .Lvector1

.Lscalar1:
    # scalar remainder: j .. n-2
    cmpq    %rdx, %rcx
    jg      .Lrowdone1

.Lscalar_loop1:
    movq    %rcx, %rax
    imulq   $8, %rax
    movsd   (%r8,%rax), %xmm0       # A[i][j]
    movsd   -8(%r8,%rax), %xmm1     # A[i][j-1]
    movsd   8(%r8,%rax), %xmm2      # A[i][j+1]
    movsd   (%r10,%rax), %xmm3      # A[i+1][j]
    movsd   (%r9,%rax), %xmm4       # A[i-1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movq    %r15, %rsi
    movq    %rbx, %rdx1
    imulq   %rbp, %rdx1
    addq    %rdx1, %rsi
    movsd   %xmm0, (%rsi,%rax)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .Lscalar_loop1

.Lrowdone1:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrowloop1

    # ---------- Pass 2: B -> A ----------
    movq    $1, %rbx
.Lrowloop2:
    cmpq    %r12, %rbx
    jge     .Lrowdone2

    movq    %r15, %r8               # B base (source)
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %r8               # B + i*row_bytes
    movq    %r8, %r9
    subq    %rbp, %r9               # B + (i-1)*row_bytes
    movq    %r8, %r10
    addq    %rbp, %r10              # B + (i+1)*row_bytes

    movq    $1, %rcx                # j=1
    leaq    -1(%r12), %r11
    leaq    -2(%r12), %rdx          # n-2

    leaq    -8(%r12), %rax          # n-8
    cmpq    %rax, %rcx
    jg      .Lscalar2

.Lvector2:
    vmovupd (%r8,%rcx,8), %ymm0     # B[i][j..j+7]
    vmovupd -8(%r8,%rcx,8), %ymm1
    vmovupd 8(%r8,%rcx,8), %ymm2
    vmovupd (%r10,%rcx,8), %ymm3
    vmovupd (%r9,%rcx,8), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm8
    vmulpd  %ymm15, %ymm8, %ymm9

    movq    %r14, %rsi              # A base (dest)
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %rsi
    vmovupd %ymm9, (%rsi,%rcx,8)

    addq    $8, %rcx
    leaq    -8(%r12), %rax
    cmpq    %rax, %rcx
    jle     .Lvector2

.Lscalar2:
    cmpq    %rdx, %rcx
    jg      .Lrowdone2

.Lscalar_loop2:
    movq    %rcx, %rax
    imulq   $8, %rax
    movsd   (%r8,%rax), %xmm0
    movsd   -8(%r8,%rax), %xmm1
    movsd   8(%r8,%rax), %xmm2
    movsd   (%r10,%rax), %xmm3
    movsd   (%r9,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movq    %r14, %rsi
    movq    %rbx, %rdx1
    imulq   %rbp, %rdx1
    addq    %rdx1, %rsi
    movsd   %xmm0, (%rsi,%rax)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .Lscalar_loop2

.Lrowdone2:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrowloop2

    # decrement tsteps
    decq    %r13
    jnz     .Ltloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
