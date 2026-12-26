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
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15          # alpha broadcast
    leaq    (,%rsi,8), %r8              # B row stride (bytes)
    leaq    (,%rdi,8), %r9              # A row stride (bytes)
    movq    %rsi, %rbx
    andq    $-4, %rbx                   # n rounded down to multiple of 4

    xorq    %r10, %r10                  # i = 0
    movq    %rcx, %r11                  # r11 = &B[i][0]
    movq    %rdx, %r15                  # r15 = &A[i][i]

.Li_loop:
    leaq    1(%r10), %r12               # k = i+1
    leaq    (%r11,%r8), %r13            # r13 = &B[k][0]
    leaq    (%r15,%r9), %r14            # r14 = &A[k][i]

.Lk_loop:
    cmpq    %rdi, %r12
    jge     .Lscale
    vbroadcastsd (%r14), %ymm1          # a = A[k][i]
    xorq    %rax, %rax
.Lj4:
    cmpq    %rbx, %rax
    jge     .Lj_tail
    vmulpd  (%r13,%rax,8), %ymm1, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lk_next
    vmulsd  (%r13,%rax,8), %xmm1, %xmm2
    vaddsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lk_next:
    incq    %r12
    addq    %r8, %r13
    addq    %r9, %r14
    jmp     .Lk_loop

.Lscale:
    xorq    %rax, %rax
.Ls4:
    cmpq    %rbx, %rax
    jge     .Ls_tail
    vmulpd  (%r11,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Ls_tail:
    cmpq    %rsi, %rax
    jge     .Li_next
    vmulsd  (%r11,%rax,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls_tail

.Li_next:
    incq    %r10
    addq    %r8, %r11
    leaq    8(%r15,%r9), %r15           # advance to &A[i+1][i+1]
    cmpq    %rdi, %r10
    jl      .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
