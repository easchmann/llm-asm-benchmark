    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    vbroadcastsd %xmm0, %ymm0          # alpha broadcast
    leaq    (,%rsi,8), %r12            # B row stride (bytes)
    leaq    (,%rdi,8), %r13            # A row stride (bytes)

    xorq    %r8, %r8                   # i = 0
    movq    %rcx, %r9                  # r9 = &B[i][0]

.Li_loop:
    leaq    1(%r8), %r10               # k = i+1
    leaq    (%r9,%r12), %r11           # r11 = &B[k][0]
    movq    %r10, %rbx
    imulq   %r13, %rbx                 # k*m*8
    leaq    (%rbx,%r8,8), %rbx
    addq    %rdx, %rbx                 # rbx = &A[k][i]

.Lk_loop:
    cmpq    %rdi, %r10
    jge     .Lscale

    vbroadcastsd (%rbx), %ymm1         # t = A[k][i]
    xorq    %rax, %rax                 # j = 0
    leaq    4(%rax), %r14
    cmpq    %rsi, %r14
    jg      .Lk_tail
.Lk_vec:
    vmulpd  (%r11,%rax,8), %ymm1, %ymm2
    vaddpd  (%r9,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    addq    $4, %rax
    leaq    4(%rax), %r14
    cmpq    %rsi, %r14
    jle     .Lk_vec
.Lk_tail:
    cmpq    %rsi, %rax
    jge     .Lk_next
    vmulsd  (%r11,%rax,8), %xmm1, %xmm2
    vaddsd  (%r9,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Lk_tail
.Lk_next:
    incq    %r10
    addq    %r12, %r11
    addq    %r13, %rbx
    jmp     .Lk_loop

.Lscale:
    xorq    %rax, %rax
    leaq    4(%rax), %r14
    cmpq    %rsi, %r14
    jg      .Ls_tail
.Ls_vec:
    vmulpd  (%r9,%rax,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    addq    $4, %rax
    leaq    4(%rax), %r14
    cmpq    %rsi, %r14
    jle     .Ls_vec
.Ls_tail:
    cmpq    %rsi, %rax
    jge     .Li_next
    vmulsd  (%r9,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Ls_tail

.Li_next:
    incq    %r8
    addq    %r12, %r9
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
