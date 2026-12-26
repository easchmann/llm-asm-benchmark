# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# 7-point 3D heat stencil; A and B updated alternately (half-steps).

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    leaq    -1(%rsi), %rax
    pushq   %rax                    # (%rsp) = n - 1, bound for i, j and scalar k

    addq    %rdi, %rdi              # two half-steps per time step
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                # r15 = 8*n*n, bytes per i-plane
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11                    # r11 = 1 + ((n-2) & -4), end of vector part in k
    vbroadcastsd .LC0(%rip), %ymm15 # 0.125

.halfstep:                          # rdx = source, rcx = destination
    movq    $1, %r8                 # i = 1 .. n-2
.i_loop:
    movq    $1, %r9                 # j = 1 .. n-2
.j_loop:
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax              # (i*n + j)*n
    leaq    (%rcx,%rax,8), %r14     # destination line (i, j, .)
    leaq    (%rdx,%rax,8), %rax     # source centre line (i, j, .)
    leaq    (%rax,%r15), %rbp       # line (i+1, j, .)
    movq    %rax, %rbx
    subq    %r15, %rbx              # line (i-1, j, .)
    movq    %rsi, %r12
    shlq    $3, %r12                # 8*n
    leaq    (%rax,%r12), %r13       # line (i, j+1, .)
    negq    %r12
    addq    %rax, %r12              # line (i, j-1, .)

    movq    $1, %r10                # k = 1
    cmpq    %r11, %r10
    jae     .scalar_loop

.vec_loop:
    vmovupd (%rax,%r10,8), %ymm0    # c
    vaddpd  %ymm0, %ymm0, %ymm1     # 2*c
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2     # d_i
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r12,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3     # d_j
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vmovupd -8(%rax,%r10,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4     # d_k
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125*d_i
    vmulpd  %ymm15, %ymm3, %ymm3    # 0.125*d_j
    vmulpd  %ymm15, %ymm4, %ymm4    # 0.125*d_k
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .vec_loop

.scalar_loop:
    cmpq    (%rsp), %r10            # k < n-1 ?
    jae     .line_done
    vmovsd  (%rax,%r10,8), %xmm0    # c
    vaddsd  %xmm0, %xmm0, %xmm1     # 2*c
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbx,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     # d_i
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r12,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3     # d_j
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vmovsd  -8(%rax,%r10,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4     # d_k
    vmulsd  %xmm15, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)
    incq    %r10
    jmp     .scalar_loop

.line_done:
    incq    %r9
    cmpq    (%rsp), %r9
    jb      .j_loop
    incq    %r8
    cmpq    (%rsp), %r8
    jb      .i_loop

    movq    %rdx, %rax              # swap source and destination
    movq    %rcx, %rdx
    movq    %rax, %rcx
    subq    $1, %rdi
    jne     .halfstep

    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
