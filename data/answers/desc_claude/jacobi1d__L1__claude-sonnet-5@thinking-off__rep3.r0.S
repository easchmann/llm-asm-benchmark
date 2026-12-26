.text
.globl jacobi1d
.type jacobi1d,@function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r15          # tsteps
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    cmpq    $1, %r15
    jl      .Ldone

    # count = n - 2 (number of elements to write, indices 1..n-2)
    movq    %r14, %rbx
    subq    $2, %rbx
    cmpq    $1, %rbx
    jl      .Ldone              # n < 3 shouldn't happen, but guard

    movq    $0x3FD5555555555555, %rax   # 1/3 as double bits
    movq    %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15         # ymm15 = {1/3,1/3,1/3,1/3}

.Ltstep_loop:
    # ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3, for i=1..n-2 ----
    movq    $1, %r8             # i
    movq    %rbx, %r9           # remaining count = n-2
.Lpass1_vec_loop:
    cmpq    $4, %r9
    jl      .Lpass1_scalar
    # load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%r12,%r8,8), %ymm0    # A[i-1 .. i+2]
    vmovupd (%r12,%r8,8), %ymm1      # A[i   .. i+3]
    vmovupd 8(%r12,%r8,8), %ymm2     # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)
    addq    $4, %r8
    subq    $4, %r9
    jmp     .Lpass1_vec_loop
.Lpass1_scalar:
    testq   %r9, %r9
    jz      .Lpass1_done
.Lpass1_scalar_loop:
    movsd   -8(%r12,%r8,8), %xmm0
    addsd   (%r12,%r8,8), %xmm0
    addsd   8(%r12,%r8,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%r8,8)
    incq    %r8
    decq    %r9
    jnz     .Lpass1_scalar_loop
.Lpass1_done:

    # ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3, for i=1..n-2 ----
    movq    $1, %r8             # i
    movq    %rbx, %r9           # remaining count
.Lpass2_vec_loop:
    cmpq    $4, %r9
    jl      .Lpass2_scalar
    vmovupd -8(%r13,%r8,8), %ymm0
    vmovupd (%r13,%r8,8), %ymm1
    vmovupd 8(%r13,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)
    addq    $4, %r8
    subq    $4, %r9
    jmp     .Lpass2_vec_loop
.Lpass2_scalar:
    testq   %r9, %r9
    jz      .Lpass2_done
.Lpass2_scalar_loop:
    movsd   -8(%r13,%r8,8), %xmm0
    addsd   (%r13,%r8,8), %xmm0
    addsd   8(%r13,%r8,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%r8,8)
    incq    %r8
    decq    %r9
    jnz     .Lpass2_scalar_loop
.Lpass2_done:

    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi1d, .-jacobi1d
