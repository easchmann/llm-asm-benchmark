.text
.globl mm2
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

    movq    %rdi, -8(%rbp)   # ni
    movq    %rsi, -16(%rbp)  # nj
    movq    %rdx, -24(%rbp)  # nk
    movq    %rcx, -32(%rbp)  # nl
    movq    %r8, -40(%rbp)   # tmp
    movq    %r9, -48(%rbp)   # A
    vmovsd  %xmm0, -56(%rbp) # alpha
    vmovsd  %xmm1, -64(%rbp) # beta

    # Load B, C, D from stack
    movq    16(%rbp), %r12   # B
    movq    24(%rbp), %r13   # C
    movq    32(%rbp), %r14   # D

    # Zero tmp (ni*nj doubles)
    movq    -8(%rbp), %rax
    imulq   -16(%rbp), %rax  # ni*nj
    movq    -40(%rbp), %rdi  # tmp pointer
    xorl    %ecx, %ecx
.Lzero_tmp:
    cmpq    %rax, %rcx
    jge     .Lzero_tmp_done
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lzero_tmp
.Lzero_tmp_done:
    vzeroupper

    # First loop: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    xorl    %r15d, %r15d     # i
    movq    -8(%rbp), %rbx   # ni
    movq    -16(%rbp), %rcx  # nj
    movq    -24(%rbp), %rdx  # nk
    movq    -40(%rbp), %rdi  # tmp
    movq    -48(%rbp), %rsi  # A

.L1i_loop:
    cmpq    %rbx, %r15
    jge     .L1i_end
    movq    %r15, %rax
    imulq   %rdx, %rax       # i*nk (A row offset)
    movq    %r15, %r8
    imulq   %rcx, %r8        # i*nj (tmp row offset)
    xorl    %r9d, %r9d       # j

.L1j_loop:
    cmpq    %rcx, %r9
    jge     .L1j_end
    leaq    (%r8,%r9), %r10  # tmp index = i*nj + j
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorl    %r11d, %r11d     # k

.L1k_loop:
    cmpq    %rdx, %r11
    jge     .L1k_end
    movq    %rax, %r10
    addq    %r11, %r10       # i*nk + k
    vmovsd  (%rsi,%r10,8), %xmm1   # A[i*nk+k]
    movq    %r11, %r10
    imulq   %rcx, %r10
    addq    %r9, %r10        # k*nj + j
    vmovsd  (%r12,%r10,8), %xmm2   # B[k*nj+j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vmulsd  -56(%rbp), %xmm1, %xmm1  # * alpha
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .L1k_loop
.L1k_end:
    leaq    (%r8,%r9), %r10
    vmovsd  %xmm0, (%rdi,%r10,8)   # tmp[i*nj+j] = sum
    incq    %r9
    jmp     .L1j_loop
.L1j_end:
    incq    %r15
    jmp     .L1i_loop
.L1i_end:

    # Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    xorl    %r15d, %r15d     # i
    movq    -8(%rbp), %rbx   # ni
    movq    -16(%rbp), %rcx  # nj
    movq    -32(%rbp), %rdx  # nl
    movq    -40(%rbp), %rdi  # tmp
    movq    %r13, %rsi       # C

.L2i_loop:
    cmpq    %rbx, %r15
    jge     .L2i_end
    movq    %r15, %rax
    imulq   %rdx, %rax       # i*nl (D row offset)
    movq    %r15, %r8
    imulq   %rcx, %r8        # i*nj (tmp row offset)
    xorl    %r9d, %r9d       # j

.L2j_loop:
    cmpq    %rdx, %r9
    jge     .L2j_end
    leaq    (%rax,%r9), %r10  # D index = i*nl + j
    vmovsd  (%r14,%r10,8), %xmm0
    vmulsd  -64(%rbp), %xmm0, %xmm0  # * beta
    xorl    %r11d, %r11d     # k

.L2k_loop:
    cmpq    %rcx, %r11
    jge     .L2k_end
    # tmp[i*nj + k] = tmp[r8 + r11]
    movq    %r8, %rbp
    addq    %r11, %rbp       # i*nj + k
    vmovsd  (%rdi,%rbp,8), %xmm1   # tmp[i*nj+k]
    # C[k*nl + j]
    movq    %r11, %rbp
    imulq   %rdx, %rbp
    addq    %r9, %rbp        # k*nl + j
    vmovsd  (%rsi,%rbp,8), %xmm2   # C[k*nl+j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .L2k_loop
.L2k_end:
    leaq    (%rax,%r9), %r10
    vmovsd  %xmm0, (%r14,%r10,8)   # D[i*nl+j] updated
    incq    %r9
    jmp     .L2j_loop
.L2j_end:
    incq    %r15
    jmp     .L2i_loop
.L2i_end:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret
