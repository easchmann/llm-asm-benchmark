# jacobi1d: 1D Jacobi stencil, x86-64 GNU as (AT&T), System V ABI.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Each half-step is one sweep: read src, write dst interior [1, n-2].
# Sweeps alternate A->B, B->A, for 2*tsteps sweeps total.
# Two interior points are processed per iteration with SSE2 packed ops,
# with a scalar tail for an odd count. divpd/divsd are used (not a
# multiply by 1/3) so results match the IEEE reference exactly.
# Only caller-saved registers are used, so no callee-saved state is touched.

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movapd  .LC3(%rip), %xmm15     # {3.0, 3.0}; low lane used by divsd
    leaq    (%rdi,%rdi), %r8       # r8  = number of sweeps = 2*tsteps
    movq    %rdx, %r9              # r9  = src (initially A)
    movq    %rcx, %r10             # r10 = dst (initially B)
    leaq    -2(%rsi), %r11         # r11 = last interior index = n-2

.Lsweep:
    movq    $1, %rax               # rax = i, first interior index

.Lpair:
    leaq    1(%rax), %rdi          # rdi = i+1
    cmpq    %r11, %rdi
    jg      .Ltail                 # i+1 > last: fall back to scalar

    # lane0 = element i, lane1 = element i+1
    movupd  -8(%r9,%rax,8), %xmm0  # [src[i-1], src[i]  ]
    movupd  (%r9,%rax,8), %xmm1    # [src[i],   src[i+1]]
    addpd   %xmm1, %xmm0           # partial sums
    movupd  8(%r9,%rax,8), %xmm1   # [src[i+1], src[i+2]]
    addpd   %xmm1, %xmm0           # (a+b)+c, same order as reference
    divpd   %xmm15, %xmm0          # divide by 3.0
    movupd  %xmm0, (%r10,%rax,8)   # dst[i], dst[i+1]
    addq    $2, %rax
    jmp     .Lpair

.Ltail:
    cmpq    %r11, %rax
    jg      .Lswap                 # no interior element left
    movsd   -8(%r9,%rax,8), %xmm0
    addsd   (%r9,%rax,8), %xmm0
    addsd   8(%r9,%rax,8), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%r10,%rax,8)

.Lswap:
    movq    %r9, %rax              # swap src and dst for next sweep
    movq    %r10, %r9
    movq    %rax, %r10
    decq    %r8
    jnz     .Lsweep

.Ldone:
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 16
.LC3:
    .double 3.0, 3.0

    .section .note.GNU-stack,"",@progbits
