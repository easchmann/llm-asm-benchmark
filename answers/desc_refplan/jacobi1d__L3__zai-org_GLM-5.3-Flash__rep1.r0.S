# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Repeat tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX (256-bit) only, no AVX-512, no calls.

    .text
    .p2align 4
    .globl jacobi1d
jacobi1d:
    # args: tsteps = rdi, n = rsi, A = rdx, B = rcx
    add     %rdi, %rdi              # rdi = 2 * tsteps (number of half-steps)
    lea     -1(%rsi), %r9           # r9 = n - 1  (exclusive end of the interior)
    lea     -2(%rsi), %rax          # n - 2
    and     $-4, %rax               # (n - 2) & ~3
    lea     1(%rax), %r8            # r8 = 1 + ((n-2) & ~3): exclusive end of vector part
    vmovapd .LC3(%rip), %ymm3       # ymm3 = 3.0 broadcast to all four lanes

.Lhalf_step:
    mov     $1, %rax                # i = 1

.Lvector_loop:
    cmp     %r8, %rax               # while i < r8
    jae     .Lscalar_loop
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   # += src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  # += src[i+1 .. i+4]
    vdivpd  %ymm3, %ymm0, %ymm0     # /= 3.0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     %r9, %rax               # while i < n - 1
    jae     .Ldone
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm3, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    xchg    %rdx, %rcx              # swap src and dst for the next half-step
    dec     %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret

    .section .rodata
    .p2align 5
.LC3:
    .double 3.0, 3.0, 3.0, 3.0
