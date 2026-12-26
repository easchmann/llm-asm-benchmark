    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rbx
    andq    $-4, %rbx               # n rounded down to multiple of 4
    leaq    (,%rdi,8), %r12         # row stride in bytes
    xorq    %r10, %r10              # i = 0
    movq    %r9, %r11               # row pointer

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1    # b = y_2[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator for x1[i]
    vxorpd  %xmm4, %xmm4, %xmm4         # scalar accumulator
    xorq    %rax, %rax                  # j = 0

.Lvec:
    cmpq    %rbx, %rax
    jge     .Ltail
    vmovupd (%r11,%rax,8), %ymm2        # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3 # * y_1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm3         # A[i][j] * y_2[i]
    vaddpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)        # x2[j] += ...
    addq    $4, %rax
    jmp     .Lvec

.Ltail:
    cmpq    %rdi, %rax
    jge     .Lrowend
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rdx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail

.Lrowend:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)        # x1[i] += sum

    addq    %r12, %r11
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
