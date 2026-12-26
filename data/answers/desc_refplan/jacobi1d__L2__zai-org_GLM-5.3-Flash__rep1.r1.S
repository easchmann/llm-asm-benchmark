    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
jacobi1d:
    # Number of half-steps = 2 * tsteps.  Each half-step reads from
    # %rdx (source) and writes to %rcx (destination); afterwards the
    # two pointers are swapped, so the first half-step goes A -> B and
    # the second B -> A.
    add     %rdi, %rdi

    # %r8 = 1 + ((n - 2) & -4): one past the last 4-element vector
    # block covering interior indices starting at 1.
    lea     -2(%rsi), %r8
    and     $-4, %r8
    lea     1(%r8), %r8

    # %r9 = n - 1: exclusive end of the interior range [1, n-2].
    lea     -1(%rsi), %r9

    # %ymm2 = 3.0 broadcast to four lanes.
    vbroadcastsd .Lthree(%rip), %ymm2

.Lstep:
    # --- vector part: i = 1; while (i < %r8; i += 4) ---
    mov     $1, %rax
.Lvec:
    cmp     %r8, %rax
    jae     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0        # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1          # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1         # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)          # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec

    # --- scalar part: while (i < n - 1) ---
.Lscalar:
    cmp     %r9, %rax
    jae     .Lendstep
    vmovsd  -8(%rdx,%rax,8), %xmm0        # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0           # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lscalar

.Lendstep:
    # Swap source and destination, next half-step.
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lstep

    # After 2*tsteps half-steps the pointers are back in place:
    # A and B both updated from their initial values.
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
