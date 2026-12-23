# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
#
# Each full step is done as two "half-steps":
#   half-step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   half-step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# The two source/destination pointers are swapped between half-steps, so
# after an even number (2*tsteps) of half-steps both A and B hold the
# latest values and the original pointer roles are restored implicitly.
#
# Interior indices are 1 .. n-2 (i.e. i < n-1).  The vector loop covers
# i in [1, r8) with r8 = 1 + ((n-2) & ~3), processing four elements at a
# time; the scalar tail loop handles the rest.  The highest index read
# is i+4 = r8 <= n-1, so no out-of-bounds access occurs.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .text
jacobi1d:
    lea     (%rdi,%rdi), %rdi          # rdi = 2 * tsteps half-steps
    lea     -1(%rsi), %r9              # r9  = n - 1 (exclusive end of interior)
    mov     %rsi, %rax
    sub     $2, %rax                   # rax = n - 2 (number of interior elements)
    and     $-4, %eax                  # round down to multiple of 4
    lea     1(%rax), %r8               # r8  = end of vector part (first scalar index)
    vbroadcastsd .Lthree(%rip), %ymm2  # ymm2 = { 3.0, 3.0, 3.0, 3.0 }  (xmm2 low lane = 3.0)

.Lhalf:
    mov     $1, %rax                   # i = 1

.Lvec:                                 # vector part: i < r8, step 4
    cmp     %r8, %rax
    jae     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0     # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0    # + src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0        # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)       # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec

.Lscalar:                              # scalar tail: i < n-1
    cmp     %r9, %rax
    jae     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0     # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0    # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0   # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0        # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)       # dst[i]
    inc     %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx                 # src <-> dst for the next half-step
    dec     %rdi
    jne     .Lhalf

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
