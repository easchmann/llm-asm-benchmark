# jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64.
#
# tsteps: %rdi, n: %rsi, A: %rdx, B: %rcx
#
# Each half-step computes dst[i] = (src[i-1]+src[i]+src[i+1])/3 for i in 1..n-2,
# reading from %rdx and writing to %rcx; then the pointers are swapped.
# The number of half-steps is 2*tsteps (even), so after all half-steps
# %rdx points to A and %rcx points to B again, as required.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    lea     (%rdi,%rdi), %rdi          # rdi = 2 * tsteps (number of half-steps)

.Lhalf:
    test    %rdi, %rdi
    je      .Ldone

    # r8 = 1 + ((n - 2) & -4) = one past the last vectorized index + ... :
    # interior indices 1..n-2; the number of interior elements rounded down
    # to a multiple of 4 is (n-2) & -4, so vectorized indices are 1..r8-1.
    lea     -2(%rsi), %r8
    and     $-4, %r8
    lea     1(%r8), %r8

    # r9 = n - 1 (one past the last interior index)
    lea     -1(%rsi), %r9

    mov     $1, %rax                   # i = 1

    # ymm2 = 3.0 broadcast to all lanes
    vbroadcastsd .Lthree(%rip), %ymm2

    # ---- vectorized part: i = 1, 5, 9, ... while i < r8 ----
.Lvec:
    cmp     %r8, %rax
    jae     .Lscalar

    vmovupd -8(%rdx,%rax,8), %ymm0     # src[i-1 .. i+2]
    vmovupd  (%rdx,%rax,8), %ymm1      # src[i   .. i+3]
    vmovupd  8(%rdx,%rax,8), %ymm3     # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)       # dst[i .. i+3]

    add     $4, %rax
    jmp     .Lvec

    # ---- scalar part: remaining i while i < n - 1 ----
.Lscalar:
    cmp     %r9, %rax
    jae     .Lswap

    vmovsd  -8(%rdx,%rax,8), %xmm0     # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0        # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)       # dst[i]

    inc     %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx                 # swap source and destination
    dec     %rdi
    jmp     .Lhalf

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0
