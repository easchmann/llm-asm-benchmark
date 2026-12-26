    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # Save original arguments
    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk

    # Compute vector part end: nj & ~3
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Initialize row index i = 0
    xorl    %r12d, %r12d

.Lrow_loop:
    # Check if i >= ni
    cmpq    0(%rsp), %r12
    jge     .Ldone

    # C row pointer = C + i*nj
    movq    %rcx, %r13
    movq    8(%rsp), %rax
    imulq   %r12, %rax
    leaq    (%rcx,%rax,8), %r13

    # A row pointer = A + i*nk
    movq    %r8, %r14
    movq    16(%rsp), %rax
    imulq   %r12, %rax
    leaq    (%r8,%rax,8), %r14

    # Step 1: Scale C row by beta
    xorl    %r15d, %r15d       # j = 0
    # Vector part
    cmpq    %rbx, %r15
    jge     .Lscalar_scale
.Lvec_scale:
    vmovupd (%r13,%r15,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r15,8)
    addq    $4, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_scale
.Lscalar_scale:
    movq    8(%rsp), %rax
    cmpq    %rax, %r15
    jge     .Lscale_done
.Lscal_scale_loop:
    vmovsd  (%r13,%r15,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r15,8)
    incq    %r15
    cmpq    %rax, %r15
    jl      .Lscal_scale_loop
.Lscale_done:

    # Step 2: Compute k loop
    xorl    %r11d, %r11d       # k = 0

.Lk_loop:
    movq    16(%rsp), %rax
    cmpq    %rax, %r11
    jge     .Lnext_row

    # s = alpha * A[i][k]
    vmovsd  (%r14,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row k = B + k*nj
    movq    8(%rsp), %rax
    imulq   %r11, %rax
    leaq    (%r9,%rax,8), %r10

    # Vector part over j
    xorl    %r15d, %r15d       # j = 0
    cmpq    %rbx, %r15
    jge     .Lscalar_mul
.Lvec_mul:
    vmovupd (%r10,%r15,8), %ymm3       # B[k][j]
    vmulpd  %ymm2, %ymm3, %ymm3       # s*B
    vmovupd (%r13,%r15,8), %ymm4       # C[i][j]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%r15,8)
    addq    $4, %r15
    cmpq    %rbx, %r15
    jl      .Lvec_mul
.Lscalar_mul:
    movq    8(%rsp), %rax
    cmpq    %rax, %r15
    jge     .Lk_done
.Lscal_mul_loop:
    vmovsd  (%r10,%r15,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r13,%r15,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%r15,8)
    incq    %r15
    cmpq    %rax, %r15
    jl      .Lscal_mul_loop
.Lk_done:
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
