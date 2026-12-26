    .text
    .globl gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
#
# y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
gesummv:
    test    %rdi, %rdi
    jle     .Lret

    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx          # limn  = n*8  (also row stride in bytes)
    shl     $3, %rbx
    mov     %rdi, %r12          # lim8  = (n & ~7)*8
    and     $-8, %r12
    shl     $3, %r12
    mov     %rdi, %r13          # lim4  = (n & ~3)*8
    and     $-4, %r13
    shl     $3, %r13
    mov     %rdi, %r14          # rows remaining

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2     # accA lo
    vxorpd  %xmm3, %xmm3, %xmm3     # accA hi
    vxorpd  %xmm4, %xmm4, %xmm4     # accB lo
    vxorpd  %xmm5, %xmm5, %xmm5     # accB hi
    xor     %rax, %rax              # j byte offset

    cmp     %r12, %rax
    jge     .L4head

.L8:
    vmovupd (%r8,%rax), %ymm6
    vmovupd 32(%r8,%rax), %ymm7
    vmulpd  (%rsi,%rax), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  32(%rsi,%rax), %ymm7, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    vmulpd  (%rdx,%rax), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmulpd  32(%rdx,%rax), %ymm7, %ymm8
    vaddpd  %ymm8, %ymm5, %ymm5
    add     $64, %rax
    cmp     %r12, %rax
    jl      .L8

.L4head:
    cmp     %r13, %rax
    jge     .Lreduce

.L4:
    vmovupd (%r8,%rax), %ymm6
    vmulpd  (%rsi,%rax), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  (%rdx,%rax), %ymm6, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    add     $32, %rax
    cmp     %r13, %rax
    jl      .L4

.Lreduce:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    cmp     %rbx, %rax
    jge     .Lstore

.Ltail:
    vmovsd  (%r8,%rax), %xmm6
    vmovsd  (%rsi,%rax), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    vmovsd  (%rdx,%rax), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    add     $8, %rax
    cmp     %rbx, %rax
    jl      .Ltail

.Lstore:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A*x)[i]
    vmulsd  %xmm1, %xmm4, %xmm4     # beta  * (B*x)[i]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)

    add     $8, %r9
    add     %rbx, %rsi
    add     %rbx, %rdx
    dec     %r14
    jnz     .Lrow

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Lret:
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
