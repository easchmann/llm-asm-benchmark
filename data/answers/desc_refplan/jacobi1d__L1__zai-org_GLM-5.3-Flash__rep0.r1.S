# jacobi1d(tsteps, n, A, B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each outer iteration is split into two half-steps: A->B then B->A,
# so after 2*tsteps half-steps the pointers are back in place and
# both A and B have been updated tsteps times.
    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    addq    %rdi, %rdi
    # r8 = 1 + ((n - 2) & -4) : end of the 4-wide vector part (i in [1, r8))
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    leaq    1(%r8), %r8
    # r9 = n - 1 : one past the last interior index (i in [1, n-2])
    leaq    -1(%rsi), %r9
    # ymm2 = 3.0 broadcast
    vbroadcastsd .LC3(%rip), %ymm2

.Lhalfstep:
    testq   %rdi, %rdi
    je      .Ldone
    movl    $1, %eax            # i = 1
    cmpq    %r8, %rax
    jae     .Lscalar

.Lvloop:                        # dst[i..i+3] = (src[i-1]+src[i]+src[i+1])/3
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvloop

.Lscalar:                       # remaining interior elements one at a time
    cmpq    %r9, %rax
    jae     .Lswap
.Lsloop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r9, %rax
    jb      .Lsloop

.Lswap:                         # src <-> dst, next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalfstep

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC3:
    .quad 0x4008000000000000        # 3.0
