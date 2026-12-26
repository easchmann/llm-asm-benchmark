    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep:
#   B[i] = (A[i-1]+A[i]+A[i+1])/3   for 1 <= i <= n-2
#   A[i] = (B[i-1]+B[i]+B[i+1])/3   for 1 <= i <= n-2
#
# Registers used: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm3, ymm4 (all
# caller-saved under System V), so no prologue/epilogue is needed.

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone                  # tsteps <= 0 : nothing to do
    cmpq    $3, %rsi
    jl      .Ldone                  # n < 3 : no interior points

    vmovsd       .Lthird(%rip), %xmm3   # scalar 1/3
    vbroadcastsd .Lthird(%rip), %ymm4   # packed 1/3

    movq    %rsi, %r8
    subq    $2, %r8                 # r8 = number of interior points (>= 1)
    movq    %rdi, %r9               # r9 = remaining timesteps

.Ltstep:
    # -------- phase 1: A -> B --------
    movq    %rdx, %r10              # src = A
    movq    %rcx, %r11              # dst = B
    movq    %r8, %rax               # remaining points
    xorl    %edi, %edi              # element offset: point index i = rdi+1

    cmpq    $4, %rax
    jl      .Ltail1
.Lvec1:
    vmovupd (%r10,%rdi,8),   %ymm0   # A[i-1 .. i+2]
    vmovupd 8(%r10,%rdi,8),  %ymm1   # A[i   .. i+3]
    vmovupd 16(%r10,%rdi,8), %ymm2   # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r11,%rdi,8)    # B[i .. i+3]
    addq    $4, %rdi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec1
.Ltail1:
    testq   %rax, %rax
    jle     .Lphase2
.Ltail1_loop:
    vmovsd  (%r10,%rdi,8), %xmm0
    vaddsd  8(%r10,%rdi,8), %xmm0, %xmm0
    vaddsd  16(%r10,%rdi,8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11,%rdi,8)
    addq    $1, %rdi
    subq    $1, %rax
    jg      .Ltail1_loop

.Lphase2:
    # -------- phase 2: B -> A --------
    movq    %rcx, %r10              # src = B
    movq    %rdx, %r11              # dst = A
    movq    %r8, %rax
    xorl    %edi, %edi

    cmpq    $4, %rax
    jl      .Ltail2
.Lvec2:
    vmovupd (%r10,%rdi,8),   %ymm0
    vmovupd 8(%r10,%rdi,8),  %ymm1
    vmovupd 16(%r10,%rdi,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r11,%rdi,8)
    addq    $4, %rdi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec2
.Ltail2:
    testq   %rax, %rax
    jle     .Lnext_t
.Ltail2_loop:
    vmovsd  (%r10,%rdi,8), %xmm0
    vaddsd  8(%r10,%rdi,8), %xmm0, %xmm0
    vaddsd  16(%r10,%rdi,8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11,%rdi,8)
    addq    $1, %rdi
    subq    $1, %rax
    jg      .Ltail2_loop

.Lnext_t:
    subq    $1, %r9
    jg      .Ltstep

    vzeroupper
.Ldone:
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.3333333333333333333333333333333333

    .section .note.GNU-stack,"",@progbits
