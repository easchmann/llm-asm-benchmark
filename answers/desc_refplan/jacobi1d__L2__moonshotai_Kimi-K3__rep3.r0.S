    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
# void jacobi1d(long tsteps (rdi), long n (rsi), double *A (rdx), double *B (rcx))
jacobi1d:
    add     %rdi, %rdi              # rdi = 2*tsteps = number of half-steps
    vbroadcastsd .LC3(%rip), %ymm2  # ymm2 = {3.0, 3.0, 3.0, 3.0}
    lea     -1(%rsi), %r9           # r9  = n-1 (scalar loop runs while i < n-1)
    lea     -2(%rsi), %rax          # rax = n-2 = number of interior points
    and     $-4, %rax               # round interior count down to a multiple of 4
    lea     1(%rax), %r8            # r8  = 1 + ((n-2) & -4) = end of vector part

.Lhalfstep:                         # src = rdx, dst = rcx
    mov     $1, %eax                # i = 1
.Lvec_loop:
    cmp     %r8, %rax
    jge     .Lscalar_loop
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # (left + center)
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # (left + center) + right
    vdivpd  %ymm2, %ymm0, %ymm0     # / 3.0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %r9, %rax
    jge     .Lnext
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lscalar_loop

.Lnext:
    mov     %rdx, %rax              # swap src and dst
    mov     %rcx, %rdx
    mov     %rax, %rcx
    dec     %rdi
    jg      .Lhalfstep              # while half-steps remain

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
