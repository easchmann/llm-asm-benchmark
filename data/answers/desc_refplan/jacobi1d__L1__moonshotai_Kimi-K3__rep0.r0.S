    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    addq    %rdi, %rdi              # rdi = 2*tsteps half-steps
    leaq    -1(%rsi), %r9           # r9 = n - 1 (end of interior)
    leaq    -2(%rsi), %r8           # r8 = n - 2
    andq    $-4, %r8                # (n - 2) & -4
    addq    $1, %r8                 # r8 = 1 + ((n - 2) & -4) = vector end
    vbroadcastsd .LC0(%rip), %ymm2  # ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lhalfstep:
    movl    $1, %eax                # i = 1
    cmpq    %r8, %rax
    jge     .Lscaltest

# vector part: dst[i..i+3] = (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]) / 3
.Lvect:
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvect

# scalar part: remaining interior elements up to n-2
.Lscaltest:
    cmpq    %r9, %rax
    jge     .Lswap
.Lscal:
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    addq    $1, %rax
    cmpq    %r9, %rax
    jl      .Lscal

# swap source and destination, next half-step
.Lswap:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
