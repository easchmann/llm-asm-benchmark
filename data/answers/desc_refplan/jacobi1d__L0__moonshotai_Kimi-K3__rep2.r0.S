    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    add     %rdi, %rdi                  # rdi = 2 * tsteps = number of half-steps
    vbroadcastsd .LC3(%rip), %ymm2      # ymm2 = {3.0, 3.0, 3.0, 3.0}
    lea     -1(%rsi), %r9               # r9 = n - 1 (interior is i < n - 1)
    lea     -2(%rsi), %r8
    andq    $-4, %r8
    addq    $1, %r8                     # r8 = 1 + ((n - 2) & -4), end of vector part
    # rdx = read pointer, rcx = write pointer (start: A -> B)
.Lhalfstep:
    mov     $1, %eax                    # i = 1
.Lvector_check:
    cmp     %r8, %rax                   # while (i < r8)
    jae     .Lscalar_check
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i   .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3       # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0         # same add order as the scalar loop
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]
    add     $4, %rax
    jmp     .Lvector_check
.Lscalar_check:
    cmp     %r9, %rax                   # while (i < n - 1)
    jae     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0# + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0         # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]
    add     $1, %rax
    jmp     .Lscalar_check
.Lswap:
    mov     %rdx, %r10                  # swap read and write pointers
    mov     %rcx, %rdx
    mov     %r10, %rcx
    sub     $1, %rdi
    jne     .Lhalfstep
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0
