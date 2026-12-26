.text
.globl mm2
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # nl
    movq    %r8, %r14       # tmp
    movq    %r9, %r15       # A
    movq    16(%rbp), %rbx  # B
    movq    24(%rbp), %rcx  # C
    movq    32(%rbp), %rdx  # D

    vmovsd  %xmm0, -8(%rbp)   # alpha
    vmovsd  %xmm1, -16(%rbp)  # beta

    # Zero tmp (ni*nj doubles)
    movq    %r10, %rax
    imulq   %r11, %rax       # ni*nj
    xorl    %r9d, %r9d
.Lzero_tmp:
    cmpq    %rax, %r9
    jge     .Lzero_tmp_done
    vmovupd %ymm0, (%r14,%r9,8)
    addq    $4, %r9
    jmp     .Lzero_tmp
.Lzero_tmp_done:
    vzeroupper

    # First loop: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    xorl    %eax, %eax      # i
.L1i_loop:
    cmpq    %r10, %rax
    jge     .L1i_end
    movq    %rax, %r8
    imulq   %r12, %r8       # i*nk
    imulq   %r11, %rax      # i*nj (row offset for tmp)
    xorl    %r9d, %r9d      # j
.L1j_loop:
    cmpq    %r11, %r9
    jge     .L1j_end
    leaq    (%rax,%r9), %rdi   # tmp index = i*nj + j
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorl    %esi, %esi      # k
.L1k_loop:
    cmpq    %r12, %rsi
    jge     .L1k_end
    movq    %r8, %rdx
    addq    %rsi, %rdx      # i*nk + k
    vmovsd  (%r15,%rdx,8), %xmm1   # A[i*nk+k]
    movq    %rsi, %rdx
    imulq   %r11, %rdx
    addq    %r9, %rdx        # k*nj + j
    vmovsd  (%rbx,%rdx,8), %xmm2   # B[k*nj+j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vmulsd  -8(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .L1k_loop
.L1k_end:
    vmovsd  %xmm0, (%r14,%rdi,8)   # tmp[i*nj+j] = sum
    incq    %r9
    jmp     .L1j_loop
.L1j_end:
    incq    %rax
    jmp     .L1i_loop
.L1i_end:

    # Reload registers for second loop
    movq    32(%rbp), %rdx   # D
    movq    24(%rbp), %rcx   # C

    # Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    xorl    %eax, %eax      # i
.L2i_loop:
    cmpq    %r10, %rax
    jge     .L2i_end
    movq    %rax, %r8
    imulq   %r13, %r8       # i*nl
    imulq   %r11, %rax      # i*nj (row offset for tmp)
    xorl    %r9d, %r9d      # j
.L2j_loop:
    cmpq    %r13, %r9
    jge     .L2j_end
    leaq    (%r8,%r9), %rdi   # D index = i*nl + j
    vmovsd  (%rdx,%rdi,8), %xmm0
    vmulsd  -16(%rbp), %xmm0, %xmm0   # * beta
    xorl    %esi, %esi      # k
.L2k_loop:
    cmpq    %r11, %rsi
    jge     .L2k_end
    # tmp[i*nj + k] = tmp[rax + rsi]
    movq    %rax, %rbx
    addq    %rsi, %rbx      # i*nj + k
    vmovsd  (%r14,%rbx,8), %xmm1   # tmp[i*nj+k]
    # C[k*nl + j]
    movq    %rsi, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx       # k*nl + j
    vmovsd  (%rcx,%rbx,8), %xmm2   # C[k*nl+j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .L2k_loop
.L2k_end:
    vmovsd  %xmm0, (%rdx,%rdi,8)   # D[i*nl+j] updated
    incq    %r9
    jmp     .L2j_loop
.L2j_end:
    incq    %rax
    jmp     .L2i_loop
.L2i_end:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
