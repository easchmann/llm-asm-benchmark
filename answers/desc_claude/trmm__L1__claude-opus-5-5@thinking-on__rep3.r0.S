    .text
    .globl  trmm
    .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15          # alpha broadcast

    leaq    (,%rsi,8), %r13             # n*8 (row stride of B)
    leaq    (,%rdi,8), %r14             # m*8 (row stride of A)

    xorq    %r8, %r8                    # i = 0
    movq    %rcx, %r9                   # r9 = &B[i][0]

.Loop_i:
    cmpq    %rdi, %r8
    jge     .Done

    leaq    1(%r8), %r10                # k = i+1
    # r11 = &A[k][i] = A + (k*m + i)*8 = A + k*m*8 + i*8
    movq    %r10, %r11
    imulq   %r14, %r11
    leaq    (%rdx,%r11), %r11
    leaq    (%r11,%r8,8), %r11
    leaq    (%r9,%r13), %r12            # r12 = &B[k][0]

.Loop_k:
    cmpq    %rdi, %r10
    jge     .Scale

    vbroadcastsd (%r11), %ymm1          # a = A[k][i]

    xorq    %rax, %rax                  # j = 0
.Loop_j_vec:
    leaq    4(%rax), %r15
    cmpq    %rsi, %r15
    jg      .Loop_j_tail
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r9,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    movq    %r15, %rax
    jmp     .Loop_j_vec

.Loop_j_tail:
    cmpq    %rsi, %rax
    jge     .Next_k
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Loop_j_tail

.Next_k:
    incq    %r10
    addq    %r14, %r11
    addq    %r13, %r12
    jmp     .Loop_k

.Scale:
    xorq    %rax, %rax
.Scale_vec:
    leaq    4(%rax), %r15
    cmpq    %rsi, %r15
    jg      .Scale_tail
    vmulpd  (%r9,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    movq    %r15, %rax
    jmp     .Scale_vec

.Scale_tail:
    cmpq    %rsi, %rax
    jge     .Next_i
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Scale_tail

.Next_i:
    incq    %r8
    addq    %r13, %r9
    jmp     .Loop_i

.Done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
