    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    add     %rdi, %rdi                  # rdi = 2 * tsteps (number of half-steps)
    vbroadcastsd .LC0(%rip), %ymm2      # 3.0 in all four lanes

    lea     -2(%rsi), %r8               # r8 = n - 2
    and     $-4, %r8                    # (n - 2) & -4
    add     $1, %r8                     # vector end: 1 + ((n - 2) & -4)
    lea     -1(%rsi), %r9               # scalar end: n - 1

.Lhalfstep:
    mov     $1, %eax                    # i = 1

    # Vector part: four elements per iteration
.Lvector:
    cmp     %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     # + src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvector

    # Scalar part: remaining interior elements
.Lscalar:
    cmp     %r9, %rax
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0         # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]
    add     $1, %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx                  # swap source and destination
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC0:
    .double 3.0
