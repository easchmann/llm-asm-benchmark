# jacobi1d for x86-64 Linux (System V, GNU as, AT&T syntax)
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Register use:
#   rdi = tsteps (remaining time steps)
#   rsi = n
#   r10 = current source array, r11 = current destination array
#   r9  = phase counter (2 sweeps per time step)
#   r8  = loop index i
#   rax = n-1 (exclusive upper bound of i)
#   xmm3 = {3.0, 3.0}
#
# Each sweep computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for
# i in [1, n-2]. The additions are performed left to right and the
# division is a true divide by 3.0, matching the C expression exactly.
# Two adjacent elements are processed per iteration with SSE2 packed
# instructions; a scalar loop handles any remaining element. Because
# the destination and source arrays are swapped after each sweep, two
# swaps per time step restore the original pointers.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    cmp     $3, %rsi
    jl      .Ldone
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdx, %r10              # r10 = A
    mov     %rcx, %r11              # r11 = B

    movsd   .Lthree(%rip), %xmm3
    unpcklpd %xmm3, %xmm3           # xmm3 = {3.0, 3.0}

    lea     -1(%rsi), %rax          # rax = n-1 (exclusive end)

.Louter:
    mov     $2, %r9                 # two sweeps per time step

.Lphase:
    mov     $1, %r8                 # i = 1

    # ---- vectorized: process i and i+1 while i+2 <= n-1 ----
.Lvec:
    mov     %r8, %rcx
    add     $2, %rcx
    cmp     %rax, %rcx
    jg      .Lscalar_start

    movupd  -8(%r10, %r8, 8), %xmm0  # [A[i-1], A[i]  ]
    movupd    (%r10, %r8, 8), %xmm1  # [A[i],   A[i+1]]
    movupd   8(%r10, %r8, 8), %xmm2  # [A[i+1], A[i+2]]
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm3, %xmm0
    movupd  %xmm0, (%r11, %r8, 8)

    add     $2, %r8
    jmp     .Lvec

    # ---- scalar tail ----
.Lscalar_start:
.Lscalar:
    cmp     %rax, %r8
    jge     .Lphase_end

    movsd   -8(%r10, %r8, 8), %xmm0
    movsd     (%r10, %r8, 8), %xmm1
    addsd   %xmm1, %xmm0
    movsd    8(%r10, %r8, 8), %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11, %r8, 8)

    inc     %r8
    jmp     .Lscalar

.Lphase_end:
    xchg    %r10, %r11              # swap source and destination
    dec     %r9
    jnz     .Lphase

    dec     %rdi
    jnz     .Louter

.Ldone:
    ret

    .size  jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
