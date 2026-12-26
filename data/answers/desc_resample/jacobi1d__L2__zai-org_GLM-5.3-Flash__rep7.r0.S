# jacobi1d - 3-point Jacobi stencil, two updates per timestep
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit) for the main vector loop, scalar SSE/AVX lane ops
# for the tail. No calls, no stack frame needed (no callee-saved regs used).
#
# Register usage:
#   rdi: tsteps counter
#   r10: A pointer
#   r11: B pointer
#   r8:  m = n-2 (number of interior points)
#   rax: j, index over interior points (element i = j+1)
#   rsi: vector-loop limit
#   ymm3: broadcast 3.0
#   ymm0-2, xmm0: scratch

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    movq    %rdx, %r10              # r10 = A
    movq    %rcx, %r11              # r11 = B
    leaq    -2(%rsi), %r8           # r8  = n - 2 (interior count)
    vbroadcastsd .Lc3(%rip), %ymm3  # ymm3 = {3.0,3.0,3.0,3.0}

.Lstep:
    # ---- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ----
    xorl    %eax, %eax              # j = 0
    leaq    -3(%r8), %rsi           # vector loop covers j = 0 .. m-4
.Lvec1:
    cmpq    %rsi, %rax
    jge     .Lrem1
    vmovupd (%r10,%rax,8), %ymm0    # A[j]
    vmovupd 8(%r10,%rax,8), %ymm1   # A[j+1]
    vmovupd 16(%r10,%rax,8), %ymm2  # A[j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r11,%rax,8)   # B[j+1 .. j+4]
    addq    $4, %rax
    jmp     .Lvec1
.Lrem1:
    cmpq    %r8, %rax               # scalar tail: j = vec_end .. m-1
    jge     .Lpass2
.Ls1:
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  16(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  .Lc3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11,%rax,8)   # B[j+1]
    incq    %rax
    cmpq    %r8, %rax
    jl      .Ls1

    # ---- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ----
.Lpass2:
    xorl    %eax, %eax
    leaq    -3(%r8), %rsi
.Lvec2:
    cmpq    %rsi, %rax
    jge     .Lrem2
    vmovupd (%r11,%rax,8), %ymm0    # B[j]
    vmovupd 8(%r11,%rax,8), %ymm1   # B[j+1]
    vmovupd 16(%r11,%rax,8), %ymm2  # B[j+2]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10,%rax,8)   # A[j+1 .. j+4]
    addq    $4, %rax
    jmp     .Lvec2
.Lrem2:
    cmpq    %r8, %rax
    jge     .Lnext
.Ls2:
    vmovsd  (%r11,%rax,8), %xmm0
    vaddsd  8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd  16(%r11,%rax,8), %xmm0, %xmm0
    vdivsd  .Lc3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10,%rax,8)   # A[j+1]
    incq    %rax
    cmpq    %r8, %rax
    jl      .Ls2

.Lnext:
    decq    %rdi
    jnz     .Lstep
    ret
.Lend:
    .size   jacobi1d, .Lend - jacobi1d

    .section .rodata
    .align  8
.Lc3:
    .double 3.0
