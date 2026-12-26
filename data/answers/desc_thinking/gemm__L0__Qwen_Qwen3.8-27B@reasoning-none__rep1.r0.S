    .globl gemm
    .text
    .p2align 4
    .type gemm, @function

gemm:
    # Args: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, r8=C, r9=A, [rsp+8]=B
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          # local space
    andq    $-32, %rsp         # align to 32
    
    # Save callee-saved
    pushq   %rax
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    
    # rbp+8 = old rsp (which has B at old_rsp+8 = rbp+16)
    movq    16(%rbp), %r15    # r15 = B
    movq    %rdi, %r12        # r12 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r14        # r14 = nk
    movq    %r8,  %rbx        # rbx = C
    movq    %r9,  %r11        # r11 = A
    # alpha in xmm0, beta in xmm1
    
    movq    $0, %rax          # i = 0

.Li:
    cmpq    %rax, %r12
    jge     .Ldone_i
    
    # C_row = C + i*nj
    imulq   %r13, %rax, %rcx  # rcx = i * nj
    leaq    (%rbx, %rcx), %rcx
    
    # C[j] *= beta
    vmovsd  %xmm1, %xmm2
    vbroadcastsd %xmm2, %ymm2
    movq    %r13, %rdx
    shrq    $2, %rdx
    movq    %rcx, %rsi
    testq   %rdx, %rdx
    jz      .Lbvd
    movq    %rdx, %r8
.Lbvl:
    vmulpd  (%rsi), %ymm2, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %r8
    jnz     .Lbvl
.Lbvd:
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lbsd
.Lbsl:
    vmulsd  (%rsi), %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lbsl
.Lbsd:
    
    # A_row = A + i*nk
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx), %rcx
    
    # C_row again
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx), %rcx
    
    vmovsd  %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3
    
    movq    $0, %r8
.Lk:
    cmpq    %r8, %r14
    jge     .Lend_k
    
    movq    %r8, %rsi
    movsd   (%rcx, %rsi, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1
    
    movq    %r8, %rsi
    imulq   %r13, %rsi
    leaq    (%r15, %rsi), %rsi
    
    movq    %r13, %rdi
    shrq    $2, %rdi
    movq    %rcx, %r9
    testq   %rdi, %rdi
    jz      .Lkvd
    movq    %rdi, %r10
.Lkvl:
    vmovupd (%r9), %ymm0
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $32, %rsi
    decq    %r10
    jnz     .Lkvl
.Lkvd:
    movq    %r13, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Lksd
.Lksl:
    vmulsd  (%rsi), %xmm1, %xmm0
    vaddsd  %xmm0, (%r9), %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jnz     .Lksl
.Lksd:
    
    incq    %r8
    jmp     .Lk
.Lend_k:
    
    incq    %rax
    jmp     .Li
.Ldone_i:
    
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rax
    movq    %rbp, %rsp
    popq    %rbp
    ret

    .size gemm, .-gemm
