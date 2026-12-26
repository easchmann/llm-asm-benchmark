# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# System V calling convention; only caller-saved registers used.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    lea     -2(%rsi), %r8           # number of interior points: n - 2
    and     $-4, %r8                # round down to a multiple of 4
    inc     %r8                     # r8 = 1 + ((n-2) & -4): end of vector part
    lea     -1(%rsi), %r9           # r9 = n - 1: one past last interior index
    add     %rdi, %rdi              # rdi = 2*tsteps: number of half-steps
    vbroadcastsd .LC0(%rip), %ymm2  # 3.0 in all four lanes

.Lhalfstep:
    # one sweep: rcx[i] = (rdx[i-1] + rdx[i] + rdx[i+1]) / 3, 1 <= i <= n-2
    mov     $1, %eax                # i = 1
    cmp     %r8, %rax
    jge     .Lscalar_check

.Lvec:                              # vector part, four points per iteration
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     # + src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0     # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    add     $4, %rax
    cmp     %r8, %rax
    jl      .Lvec

.Lscalar_check:
    cmp     %r9, %rax
    jge     .Lswap

.Lscalar:                           # scalar tail: i < n-1
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %r9, %rax
    jl      .Lscalar

.Lswap:
    xchg    %rdx, %rcx              # next half-step goes the other direction
    sub     $1, %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 3.0
