# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
# Assembles with: gcc -c jacobi1d.S (GNU as, AT&T syntax)

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    # rdi := 2 * tsteps  (each half-step produces one of the two loops)
    lea    (%rdi,%rdi), %rdi

    # r8 = 1 + ((n - 2) & -4): end of the 4-wide vector part
    lea    -2(%rsi), %r8
    and    $-4, %r8
    lea    1(%r8), %r8

    # r9 = n - 1: end of the interior
    lea    -1(%rsi), %r9

    # ymm2 = broadcast 3.0
    vmovapd three_const(%rip), %ymm2

.Lhalf:
    # ---- vector part: i = 1, 5, 9, ... while i < r8 ----
    mov    $1, %rax
.Lvec:
    cmp    %r8, %rax
    jae    .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0        # src[i-1..i+2]
    vmovupd (%rdx,%rax,8),   %ymm1        # src[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8),  %ymm1        # src[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)          # dst[i..i+3]
    add     $4, %rax
    jmp     .Lvec

    # ---- scalar part: i while i < n - 1 ----
.Lscalar:
    cmp    %r9, %rax
    jae    .Ldone
    vmovsd -8(%rdx,%rax,8), %xmm0         # src[i-1]
    vaddsd (%rdx,%rax,8),   %xmm0, %xmm0  # + src[i]
    vaddsd 8(%rdx,%rax,8),  %xmm0, %xmm0  # + src[i+1]
    vdivsd %xmm2, %xmm0, %xmm0            # / 3.0
    vmovsd %xmm0, (%rcx,%rax,8)           # dst[i]
    inc    %rax
    jmp    .Lscalar

.Ldone:
    # swap source and destination (A <-> B) for the next half-step
    xchg   %rdx, %rcx
    dec    %rdi
    jnz    .Lhalf

    # after an even number of half-steps, A and B hold their final values
    vzeroupper
    ret

    .size jacobi1d, . - jacobi1d

    .section .rodata
    .align 32
three_const:
    .double 3.0, 3.0, 3.0, 3.0
