    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text

# SWEEP src, dst : dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i+1][j]+src[i-1][j])
# uses: rbx = n*8, r13 = n-1, ymm15 = broadcast 0.2
.macro SWEEP src, dst
    movq    $1, %r8                 # i = 1
    movq    \src, %r9
    addq    %rbx, %r9               # r9 = &src[1][0]
    movq    \dst, %r10
    addq    %rbx, %r10              # r10 = &dst[1][0]
.Lrow\@:
    movq    %r9, %r11
    subq    %rbx, %r11              # up row
    leaq    (%r9,%rbx), %r12        # down row
    movl    $1, %eax                # j = 1
.Lvec\@:
    leaq    4(%rax), %r14
    cmpq    %r13, %r14
    jg      .Lsc\@
    vmovupd (%r9,%rax,8), %ymm0
    vaddpd  -8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r9,%rax,8), %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  (%r11,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Lvec\@
.Lsc\@:
    cmpq    %r13, %rax
    jge     .Lrowend\@
    vmovsd  (%r9,%rax,8), %xmm0
    vaddsd  -8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r9,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%r11,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .Lsc\@
.Lrowend\@:
    addq    %rbx, %r9
    addq    %rbx, %r10
    incq    %r8
    cmpq    %r13, %r8
    jl      .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    0(,%rsi,8), %rbx        # row stride in bytes
    leaq    -1(%rsi), %r13          # exclusive upper bound for i and j
    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    SWEEP   %rdx, %rcx              # B <- f(A)
    SWEEP   %rcx, %rdx              # A <- f(B)
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
