    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    add     %rdi, %rdi              # rdi = 2*tsteps (half-steps)
    lea     -2(%rsi), %r8           # r8 = n - 2 (number of interior points)
    and     $-4, %r8                # r8 = (n-2) & -4
    inc     %r8                     # r8 = 1 + ((n-2) & -4): end of vector part
    lea     -1(%rsi), %r9           # r9 = n - 1: end of interior
    vbroadcastsd .LC0(%rip), %ymm2  # 3.0 in all four lanes

    # each iteration: one half-step, src = rdx, dst = rcx
.Lhalfstep:
    mov     $1, %eax                # i = 1
    cmp     %r8, %rax
    jge     .Lscalar                # fewer than 4 vector iterations worth
    .p2align 4
.Lvector:
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0     # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    add     $4, %rax
    cmp     %r8, %rax
    jl      .Lvector

.Lscalar:
    cmp     %r9, %rax
    jge     .Lswap
    .p2align 4
.Lscalarloop:
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    inc     %rax
    cmp     %r9, %rax
    jl      .Lscalarloop

.Lswap:
    xchg    %rdx, %rcx              # swap src and dst
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
