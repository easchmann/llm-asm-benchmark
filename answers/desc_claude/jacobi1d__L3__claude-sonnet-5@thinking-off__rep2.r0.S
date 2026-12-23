# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2

    .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    # n must be at least 3; interior count = n-2
    subq    $2, %rsi
    jle     .Ldone          # if n-2 <= 0, nothing to do

    testq   %rdi, %rdi
    jle     .Ldone          # tsteps <= 0, nothing to do

    # save args
    movq    %rdi, %r8       # r8 = tsteps
    movq    %rsi, %r9       # r9 = interior count (n-2)
    movq    %rdx, %r10      # r10 = A
    movq    %rcx, %r11      # r11 = B

    vmovsd  .Lthird(%rip), %xmm15   # constant 1/3 in xmm15 (broadcast later)
    vbroadcastsd .Lthird(%rip), %ymm15

.Ltstep_loop:
    # ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ----
    movq    $1, %rax             # index i, starts at 1
    movq    %r9, %rcx
    addq    $1, %rcx             # rcx = n-1 (exclusive upper bound, i < n-1)

.Lpass1_vec:
    movq    %rcx, %rdx
    subq    %rax, %rdx           # remaining = (n-1) - i
    cmpq    $4, %rdx
    jl      .Lpass1_scalar

    # load A[i-1..i+2] region: need A[i-1], A[i], A[i+1] for 4 lanes
    leaq    -8(%r10,%rax,8), %rsi    # &A[i-1]
    vmovupd (%rsi), %ymm0             # A[i-1 .. i+2]
    vmovupd 8(%rsi), %ymm1            # A[i .. i+3]
    vmovupd 16(%rsi), %ymm2           # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r11,%rax,8), %rsi
    vmovupd %ymm3, (%rsi)

    addq    $4, %rax
    jmp     .Lpass1_vec

.Lpass1_scalar:
    cmpq    %rcx, %rax
    jge     .Lpass1_done
    movsd   -8(%r10,%rax,8), %xmm0   # A[i-1]
    addsd   (%r10,%rax,8), %xmm0     # + A[i]
    addsd   8(%r10,%rax,8), %xmm0    # + A[i+1]
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Lpass1_scalar
.Lpass1_done:

    # ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ----
    movq    $1, %rax
    movq    %r9, %rcx
    addq    $1, %rcx

.Lpass2_vec:
    movq    %rcx, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lpass2_scalar

    leaq    -8(%r11,%rax,8), %rsi
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r10,%rax,8), %rsi
    vmovupd %ymm3, (%rsi)

    addq    $4, %rax
    jmp     .Lpass2_vec

.Lpass2_scalar:
    cmpq    %rcx, %rax
    jge     .Lpass2_done
    movsd   -8(%r11,%rax,8), %xmm0
    addsd   (%r11,%rax,8), %xmm0
    addsd   8(%r11,%rax,8), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .Lpass2_scalar
.Lpass2_done:

    decq    %r8
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    ret

    .size jacobi1d,.-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .quad 0x3FD5555555555555   # 1.0/3.0
