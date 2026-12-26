.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 32
.L_1by3:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
jacobi1d:
    # Save parameters
    movq    %rdi, %r8       # tsteps
    movq    %rsi, %r9       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B

    # compute count = n - 2
    subq    $2, %r9

    # vector_iters = count >> 2, remainder = count & 3
    movq    %r9, %rax
    shrq    $2, %rax
    movq    %rax, %rcx      # rcx = vector_iters
    andq    $3, %r9         # r9 = remainder

    # if tsteps == 0, exit
    testq   %r8, %r8
    jz      .Lend

.Louter:
    # ---------- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    movq    %r10, %rsi      # src = A
    movq    %r11, %rdi      # dst = B

    # vector loop
    xorq    %rdx, %rdx
    testq   %rcx, %rcx
    jz      .Lpass1_vec_done
.Lpass1_vec_loop:
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_1by3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Lpass1_vec_loop
.Lpass1_vec_done:

    # scalar remainder
    addq    $8, %rdi        # dst now points to first scalar output
    xorq    %rdx, %rdx
    testq   %r9, %r9
    jz      .Lpass1_scalar_done
.Lpass1_scalar_loop:
    movsd   (%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    addsd   16(%rsi), %xmm0
    mulsd   .L_1by3(%rip), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lpass1_scalar_loop
.Lpass1_scalar_done:

    # ---------- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
    movq    %r11, %rsi      # src = B
    movq    %r10, %rdi      # dst = A

    # vector loop
    xorq    %rdx, %rdx
    testq   %rcx, %rcx
    jz      .Lpass2_vec_done
.Lpass2_vec_loop:
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_1by3(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Lpass2_vec_loop
.Lpass2_vec_done:

    # scalar remainder
    addq    $8, %rdi
    xorq    %rdx, %rdx
    testq   %r9, %r9
    jz      .Lpass2_scalar_done
.Lpass2_scalar_loop:
    movsd   (%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    addsd   16(%rsi), %xmm0
    mulsd   .L_1by3(%rip), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lpass2_scalar_loop
.Lpass2_scalar_done:

    # Decrement tsteps and loop
    decq    %r8
    jnz     .Louter

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
