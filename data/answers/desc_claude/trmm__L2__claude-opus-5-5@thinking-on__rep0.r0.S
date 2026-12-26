    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm0, %ymm0          # alpha broadcast
    leaq    (,%rsi,8), %r10            # row stride of B in bytes
    leaq    (,%rdi,8), %r12            # row stride of A in bytes
    leaq    -4(%rsi), %r13             # n - 4
    movq    %rcx, %r9                  # r9 = &B[i][0]
    xorq    %r8, %r8                   # i = 0

.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r11               # k = i + 1
    leaq    (%r9,%r10), %rax           # rax = &B[k][0]
    movq    %r11, %rcx
    imulq   %rdi, %rcx
    addq    %r8, %rcx
    leaq    (%rdx,%rcx,8), %rcx        # rcx = &A[k*m + i]

.Lk_loop:
    cmpq    %rdi, %r11
    jge     .Lscale

    vbroadcastsd (%rcx), %ymm1         # a = A[k][i]
    xorq    %rbx, %rbx                 # j = 0
.Lj4:
    cmpq    %r13, %rbx
    jg      .Ljtail
    vmovupd (%rax,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r9,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rbx,8)
    addq    $4, %rbx
    jmp     .Lj4
.Ljtail:
    cmpq    %rsi, %rbx
    jge     .Lk_next
    vmovsd  (%rax,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Ljtail

.Lk_next:
    incq    %r11
    addq    %r10, %rax
    addq    %r12, %rcx
    jmp     .Lk_loop

.Lscale:
    xorq    %rbx, %rbx
.Ls4:
    cmpq    %r13, %rbx
    jg      .Lstail
    vmulpd  (%r9,%rbx,8), %ymm0, %ymm2
    vmovupd %ymm2, (%r9,%rbx,8)
    addq    $4, %rbx
    jmp     .Ls4
.Lstail:
    cmpq    %rsi, %rbx
    jge     .Li_next
    vmulsd  (%r9,%rbx,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Lstail

.Li_next:
    incq    %r8
    addq    %r10, %r9
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
