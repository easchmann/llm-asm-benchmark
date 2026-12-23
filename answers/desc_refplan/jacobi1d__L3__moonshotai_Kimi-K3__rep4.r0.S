    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi                      # rdi = 2*tsteps (number of half-steps)
    leaq    -1(%rsi), %r9                   # r9 = n-1: end of interior range
    leaq    -2(%rsi), %rax                  # rax = n-2 (interior element count)
    andq    $-4, %rax
    leaq    1(%rax), %r8                    # r8 = 1 + ((n-2) & -4): end of vector range
    vbroadcastsd .LC3(%rip), %ymm2          # ymm2 = [3.0, 3.0, 3.0, 3.0]

.Lhalf:
    movq    $1, %rax                        # i = 1

.Lvec:                                      # dst[i..i+3] = (src[i-1..i+2] + src[i..i+3] + src[i+1..i+4]) / 3
    cmpq    %r8, %rax
    jge     .Lscal
    vmovupd -8(%rdx,%rax,8), %ymm0          # src[i-1 .. i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     # + src[i .. i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    # + src[i+1 .. i+4]
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)            # dst[i .. i+3]
    addq    $4, %rax
    jmp     .Lvec

.Lscal:                                     # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
    cmpq    %r9, %rax
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0          # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)            # dst[i]
    addq    $1, %rax
    jmp     .Lscal

.Lswap:
    xchgq   %rdx, %rcx                      # swap source and destination
    subq    $1, %rdi
    jnz     .Lhalf

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
