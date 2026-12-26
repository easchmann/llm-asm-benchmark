    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two identical sweeps  dst[i] = (src[i-1]+src[i]+src[i+1])/3
# for i = 1..n-2, so the whole computation is 2*tsteps sweeps with the
# src/dst pointers exchanged after each one.  Leaf function: no calls, no
# stack usage, no callee-saved registers touched.
#
# Register use:
#   r8   = src pointer (starts at A), r9 = dst pointer (starts at B)
#   r10  = half-steps remaining (2*tsteps)
#   rdx  = n-1          (exclusive end of scalar loop, i < n-1)
#   r11  = vec_end = 1 + ((n-2) & ~3)  (exclusive end of 4-wide loop)
#   rax  = i, the running element index
#   ymm4 = 3.0 broadcast to all 4 lanes (scalar loop uses its low lane xmm4)
#
jacobi1d:
    leaq    (%rdi,%rdi), %r10       # r10 = 2*tsteps
    testq   %r10, %r10
    je      .Ldone                  # nothing to do (contract says tsteps >= 1)
    movq    %rdx, %r8               # src = A
    movq    %rcx, %r9               # dst = B
    leaq    -1(%rsi), %rdx          # rdx = n - 1
    movq    %rsi, %rax
    subq    $2, %rax                # n - 2  (>= 1 since n >= 3)
    andq    $-4, %rax               # floor((n-2)/4) * 4
    leaq    1(%rax), %r11           # vec_end = 1 + floor((n-2)/4)*4
    vbroadcastsd .LCthree(%rip), %ymm4

    .p2align 4
.Lhalfstep:                         # one full sweep: dst = stencil(src)
    movl    $1, %eax                # i = 1
    cmpq    %r11, %rax
    jge     .Lscalar_entry          # fewer than 4 interior points
    .p2align 4
.Lvec:                              # 4 doubles per iteration
    vmovupd -8(%r8,%rax,8), %ymm0   # ymm0 = src[i-1 .. i+2]
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0     # (left + center)
    vaddpd  8(%r8,%rax,8), %ymm0, %ymm0    # (left + center) + right
    vdivpd  %ymm4, %ymm0, %ymm0            # ... / 3.0
    vmovupd %ymm0, (%r9,%rax,8)     # dst[i .. i+3]
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lvec
.Lscalar_entry:                     # 0..3 leftover interior points
    cmpq    %rdx, %rax
    jge     .Lswap
    .p2align 4
.Lscalar:
    vmovsd  -8(%r8,%rax,8), %xmm0   # src[i-1]
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%r8,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm4, %xmm0, %xmm0            # / 3.0
    vmovsd  %xmm0, (%r9,%rax,8)     # dst[i]
    addq    $1, %rax
    cmpq    %rdx, %rax
    jl      .Lscalar
.Lswap:
    xchgq   %r8, %r9                # next sweep goes the other way
    subq    $1, %r10
    jne     .Lhalfstep

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8, "aM", @progbits, 8
    .p2align 3
.LCthree:
    .double 3.0

    .section .note.GNU-stack, "", @progbits
