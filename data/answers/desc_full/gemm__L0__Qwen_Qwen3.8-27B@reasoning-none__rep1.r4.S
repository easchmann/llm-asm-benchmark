	.text
	.globl gemm
	.type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B

    movq    %rdi, %rbx      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r12      # nk
    movsd   %xmm0, %xmm6    # alpha
    movsd   %xmm1, %xmm7    # beta
    movq    %rcx, %r15      # C
    movq    %r8,  %r13      # A
    movq    %r9,  %r10      # B

    xorl    %eax, %eax      # i = 0

.Louter:
    cmpq    %rax, %rbx
    jge     .Ldone

    # Compute C_row = C + i * nj
    movq    %r14, %r11
    imulq   %rax, %r11
    leaq    (%r15, %r11, 8), %r11

    # Scale C row by beta: for j in 0..nj-1, C_row[j] *= beta
    xorl    %ecx, %ecx
.Lscale:
    cmpq    %rcx, %r14
    jge     .Lstartk

    leaq    (%r11, %rcx, 8), %r8
    movsd   (%r8), %xmm2
    mulsd   %xmm7, %xmm2
    movsd   %xmm2, (%r8)
    incq    %rcx
    jmp     .Lscale

.Lstartk:
    xorl    %edi, %edi      # k = 0
.Lkloop:
    cmpq    %rdi, %r12
    jge     .Lnexti

    # Compute A_val = A[i*nk + k]
    movq    %r12, %r8
    imulq   %rax, %r8
    leaq    (%r13, %r8, 8), %r8
    leaq    (%r8, %rdi, 8), %r8
    movsd   (%r8), %xmm2
    mulsd   %xmm6, %xmm2    # xmm2 = alpha * A[i*nk+k]

    xorl    %ecx, %ecx      # j = 0
.Ljloop:
    cmpq    %rcx, %r14
    jge     .Lnextk

    # Compute B_val = B[k*nj + j]
    movq    %r14, %r8
    imulq   %rdi, %r8
    leaq    (%r10, %r8, 8), %r8
    leaq    (%r8, %rcx, 8), %r8
    movsd   (%r8), %xmm3

    # Compute C_val index: C_row + j
    leaq    (%r11, %rcx, 8), %r8
    movsd   (%r8), %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r8), %xmm4
    movsd   %xmm4, (%r8)

    incq    %rcx
    jmp     .Ljloop

.Lnextk:
    incq    %rdi
    jmp     .Lkloop

.Lnexti:
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leave
    ret

	.size gemm, .-gemm
