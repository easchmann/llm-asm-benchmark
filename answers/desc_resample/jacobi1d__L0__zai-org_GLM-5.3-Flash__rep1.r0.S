# jacobi1d - Jacobi 1D stencil, 5-point (3-tap), two sweeps per timestep.
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i in [1, n-2]
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i in [1, n-2]
#
# Each sweep is vectorized with AVX (4 doubles per iteration) plus a
# scalar tail. Outputs index i reads src[i-1..i+1]; a 256-bit store at
# dst+i covers outputs i..i+3, fed by unaligned loads at src+(i-1), src+i,
# src+i+1. Lane k of the sum is ((src[i-1+k] + src[i+k]) + src[i+1+k]),
# matching the C left-associative evaluation exactly, followed by a
# binary64 division by 3.0. Main vector loop runs while i <= n-5
# (so i+3 <= n-2); the rest is handled scalar.

    .text
    .globl  jacobi1d
    .p2align 4

# SWEEP <vec_label> <tail_label> <scalar_label> <done_label>
#   src = %rdx, dst = %rcx, n = %rbx, 3.0 broadcast in %ymm15.
#   Clobbers %r8 (i), %r10, %r11, %rax-free, %ymm0/%ymm1/%xmm0.
.macro SWEEP lv, lt, ls, ld
    lea     -5(%rbx), %r11          # vector loop limit: i <= n-5
    lea     -2(%rbx), %r10          # overall limit:      i <= n-2
    mov     $1, %r8                 # i = 1
    cmp     %r11, %r8
    jg      \lt                     # n < 6: no vector iterations
\lv:
    vmovupd -8(%rdx,%r8,8), %ymm0   # src[i-1 .. i+2]
    vmovupd 0(%rdx,%r8,8), %ymm1    # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # (src[i-1] + src[i]) per lane
    vmovupd 8(%rdx,%r8,8), %ymm1    # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # ... + src[i+1] per lane
    vdivpd  %ymm15, %ymm0, %ymm0    # / 3.0
    vmovupd %ymm0, (%rcx,%r8,8)     # dst[i .. i+3]
    add     $4, %r8
    cmp     %r11, %r8
    jle     \lv
\lt:
    cmp     %r10, %r8
    jg      \ld
\ls:
    vmovsd  -8(%rdx,%r8,8), %xmm0   # src[i-1]
    vaddsd  0(%rdx,%r8,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0   # + src[i+1]
    vdivsd  %xmm15, %xmm0, %xmm0    # / 3.0
    vmovsd  %xmm0, (%rcx,%r8,8)     # dst[i]
    inc     %r8
    cmp     %r10, %r8
    jle     \ls
\ld:
.endm

    .p2align 4
jacobi1d:
    push    %rbx
    push    %r12
    mov     %rdi, %r12              # r12 = tsteps
    mov     %rsi, %rbx              # rbx = n
    vbroadcastsd .Lthree(%rip), %ymm15

.Ltimestep:
    # Sweep 1: src = A (%rdx), dst = B (%rcx)
    SWEEP   .Lvec1, .Ltail1, .Lsc1, .Ldone1

    # Swap A and B: %rdx <- old %rcx, %rcx <- old %rdx
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx

    # Sweep 2: src = B (%rdx), dst = A (%rcx)
    SWEEP   .Lvec2, .Ltail2, .Lsc2, .Ldone2

    dec     %r12
    jne     .Ltimestep

    vzeroupper
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
