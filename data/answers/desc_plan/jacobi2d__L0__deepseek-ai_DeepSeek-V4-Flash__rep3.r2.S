.globl jacobi2d
.text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               # stack space for constants and alignment

    # Save arguments
    movq    %rdi, %r13              # tsteps
    movq    %rsi, %r12              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # B

    # Guard: n<3 or tsteps<1 -> nothing to do
    cmpq    $3, %r12
    jl      .Ldone
    cmpq    $1, %r13
    jl      .Ldone

    # row_bytes = n * 8
    leaq    (%r12,%r12,8), %rax     # 9*n
    subq    %r12, %rax              # 8*n
    movq    %rax, %rbp              # rbp = row_bytes

    # Broadcast 0.2 for vector (ymm15) and scalar (xmm15)
    movq    $0x3FC999999999999A, %rax
    movq    %rax, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm15
    vmovsd  -8(%rsp), %xmm15        # scalar 0.2

    # Outer tsteps loop
.Ltloop:

    # ================= PASS 1: A -> B =================
    movq    $1, %rbx                # i = 1
.Lrowloop1:
    cmpq    %r12, %rbx
    jge     .Lrowdone1              # i >= n (actually i >= n because loop goes to n-1)

    # Row pointers for A
    movq    %r14, %r8               # base A
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %r8               # r8 = A + i*row_bytes
    movq    %r8, %r9
    subq    %rbp, %r9               # r9 = A + (i-1)*row_bytes
    movq    %r8, %r10
    addq    %rbp, %r10              # r10 = A + (i+1)*row_bytes

    # Destination B + i*row_bytes
    movq    %r15, %rsi
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %rsi              # rsi = B + i*row_bytes

    # Column loop setup
    movq    $1, %rcx                # j = 1
    leaq    -2(%r12), %rdx          # n-2 = last interior column index

    # Vector part: while j+8 <= n-1  =>  j <= n-9
    # We process 8 columns at once: j, j+1, ..., j+7 must all be <= n-2
    # so j+7 <= n-2  => j <= n-9
    leaq    -8(%r12), %rax          # n-8
    cmpq    %rax, %rcx
    jg      .Lscalar1               # if 1 > n-8, skip vector

.Lvector1:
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

    vmovupd %ymm9, (%rsi,%rcx,8)    # B[i][j..j+7]

    addq    $8, %rcx
    leaq    -8(%r12), %rax          # n-8
    cmpq    %rax, %rcx
    jle     .Lvector1

.Lscalar1:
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

    movsd   %xmm0, (%rsi,%rax)      # B[i][j]

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .Lscalar_loop1

.Lrowdone1:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrowloop1              # i < n-1 (loop condition i < n-1)

    # ================= PASS 2: B -> A =================
    movq    $1, %rbx                # i = 1
.Lrowloop2:
    cmpq    %r12, %rbx
    jge     .Lrowdone2

    # Row pointers for B (source)
    movq    %r15, %r8               # base B
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %r8               # r8 = B + i*row_bytes
    movq    %r8, %r9
    subq    %rbp, %r9               # r9 = B + (i-1)*row_bytes
    movq    %r8, %r10
    addq    %rbp, %r10              # r10 = B + (i+1)*row_bytes

    # Destination A + i*row_bytes
    movq    %r14, %rsi
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %rax, %rsi              # rsi = A + i*row_bytes

    movq    $1, %rcx                # j = 1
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

    vmovupd %ymm9, (%rsi,%rcx,8)    # A[i][j..j+7]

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

    movsd   %xmm0, (%rsi,%rax)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .Lscalar_loop2

.Lrowdone2:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lrowloop2

    decq    %r13
    jnz     .Ltloop

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
