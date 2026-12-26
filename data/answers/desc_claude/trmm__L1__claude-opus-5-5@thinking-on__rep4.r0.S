    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    vbroadcastsd %xmm0, %ymm1          # ymm1 = alpha broadcast
    movq    %rsi, %rbx
    andq    $-4, %rbx                  # rbx = n rounded down to multiple of 4
    xorq    %r8, %r8                   # i = 0
.Li:
    movq    %rdx, %r9                  # r9 -> A[i][i] (A + i*8 + i*m*8 ... maintained as column ptr)
    movq    %rcx, %r10                 # r10 -> B row i
    leaq    1(%r8), %r11               # k = i+1
.Lk:
    cmpq    %rdi, %r11
    jge     .Lscale
    leaq    (%r9,%rdi,8), %r9          # r9 -> A[k][i]
    leaq    (%r10,%rsi,8), %r10        # r10 -> B row k
    vbroadcastsd (%r9), %ymm2          # a = A[k][i]
    xorq    %rax, %rax                 # j = 0
.Lvec:
    cmpq    %rbx, %rax
    jge     .Ltail
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Ltail:
    cmpq    %rsi, %rax
    jge     .Lknext
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ltail
.Lknext:
    incq    %r11
    jmp     .Lk

.Lscale:
    xorq    %rax, %rax
.Lsvec:
    cmpq    %rbx, %rax
    jge     .Lstail
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lsvec
.Lstail:
    cmpq    %rsi, %rax
    jge     .Linext
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lstail

.Linext:
    leaq    (%rcx,%rsi,8), %rcx        # next B row
    addq    $8, %rdx                   # next column of A
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li

    vzeroupper
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
