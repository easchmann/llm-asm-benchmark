    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
jacobi1d:
    add     %rdi, %rdi              # rdi = 2 * tsteps (number of half-steps)
    lea     -1(%rsi), %r9           # r9 = n - 1 (scalar loop end)
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    add     $1, %r8                 # r8 = 1 + ((n - 2) & -4) (vector loop end)
    vbroadcastsd .LC3(%rip), %ymm2  # 3.0 in all four lanes

# Half-step: src = rdx, dst = rcx; 1st time A -> B, 2nd B -> A, ...
.Lhalf:
    mov     $1, %eax                # i = 1
    cmp     %rax, %r8
    jle     .Lscalar                # fewer than 4 interior elements
    .p2align 4
.Lvec:                              # dst[i..i+3] = (src[i-1..]+src[i..]+src[i+1..])/3
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd (%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %rax, %r8
    jg      .Lvec
.Lscalar:
    cmp     %rax, %r9
    jle     .Lswap                  # i >= n-1: nothing left
.Lsloop:                            # dst[i] = (src[i-1]+src[i]+src[i+1])/3
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rax, %r9
    jg      .Lsloop
.Lswap:
    xchg    %rdx, %rcx              # swap source/destination
    sub     $1, %rdi
    jnz     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
