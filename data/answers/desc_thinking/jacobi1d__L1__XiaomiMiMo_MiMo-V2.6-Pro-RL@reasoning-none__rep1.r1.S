    .text
    .globl jacobi1d
    .p2align 4, 0x90
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    vbroadcastsd    .LC_1o3(%rip), %ymm15
    leaq    -1(%rsi), %r9

.Ltsteps:
    movq    $1, %r8

.LBvec:
    leaq    3(%r8), %rax
    cmpq    %r9, %rax
    jge     .LBsca
    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd (%rdx,%r8,8), %ymm1
    vmovupd 8(%rdx,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .LBvec

.LBsca:
    cmpq    %r9, %r8
    jge     .LAfromB
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
    vmulsd  .LC_1o3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .LBsca

.LAfromB:
    movq    $1, %r8

.LAvec:
    leaq    3(%r8), %rax
    cmpq    %r9, %rax
    jge     .LAsca
    vmovupd -8(%rcx,%r8,8), %ymm0
    vmovupd (%rcx,%r8,8), %ymm1
    vmovupd 8(%rcx,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r8,8)
    addq    $4, %r8
    jmp     .LAvec

.LAsca:
    cmpq    %r9, %r8
    jge     .Linterr
    vmovsd  -8(%rcx,%r8,8), %xmm0
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vmulsd  .LC_1o3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)
    incq    %r8
    jmp     .LAsca

.Linterr:
    decq    %rdi
    jg      .Ltsteps

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC_1o3:
    .double 0.33333333333333333333333333333333333333333
