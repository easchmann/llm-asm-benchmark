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
    pushq   %rax
    pushq   %rcx
    pushq   %r8
    pushq   %r9

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8 = A
    # r9 = B

    movq    %rdi, %rbx
    movq    %rsi, %r14
    movq    %rdx, %r12
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    movq    %rcx, %r15
    movq    %r8,  %r13
    movq    %r9,  %r10

    xorl    %eax, %eax

.Louter:
    cmpq    %rax, %rbx
    jge     .Ldone

    # r11 = &C[i*nj]
    movq    %r14, %r11
    imulq   %rax, %r11
    leaq    (%r15, %r11, 8), %r11

    # Scale C row by beta
    xorl    %ecx, %ecx
.Lscale:
    cmpq    %rcx, %r14
    jge     .Lstartk

    leaq    (%r11, %rcx, 8), %rdi
    movsd   (%rdi), %xmm2
    mulsd   %xmm7, %xmm2
    movsd   %xmm2, (%rdi)
    incq    %rcx
    jmp     .Lscale

.Lstartk:
    xorl    %edi, %edi
.Lkloop:
    cmpq    %rdi, %r12
    jge     .Lnexti

    # Load A[i*nk+k]
    movq    %r12, %r11
    imulq   %rax, %r11
    leaq    (%r13, %r11, 8), %r11
    leaq    (%r11, %rdi, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm6, %xmm2

    xorl    %ecx, %ecx
.Ljloop:
    cmpq    %rcx, %r14
    jge     .Lnextk

    # B[k*nj+j]
    movq    %r14, %r11
    imulq   %rdi, %r11
    leaq    (%r10, %r11, 8), %r11
    leaq    (%r11, %rcx, 8), %r11
    movsd   (%r11), %xmm3

    # C[i*nj+j]
    movq    %r14, %r11
    imulq   %rax, %r11
    leaq    (%r15, %r11, 8), %r11
    leaq    (%r11, %rcx, 8), %r11

    movsd   (%r11), %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   %xmm6, %xmm4

    movsd   (%r11), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r11)

    incq    %rcx
    jmp     .Ljloop

.Lnextk:
    incq    %rdi
    jmp     .Lkloop

.Lnexti:
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rax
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
