    .text
    .globl  scal
    .type   scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # broadcast a to all lanes of ymm0
    vbroadcastsd    %xmm0, %xmm0

    # compute end pointer of the 4-multiple part of x
    movq    %rdi, %rax
    andq    $~3, %rax               # count of doubles handled in vector loop
    leaq    (%rsi,%rax,8), %rdx     # end pointer

.Lloop:
    cmpq    %rdx, %rsi
    je      .Ltail
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    jmp     .Lloop

.Ltail:
    # handle remaining n & 3 elements (up to 3) with scalar ops
    movl    $3, %eax
    andl    %edi, %eax              # rax = n & 3
    testl   %eax, %eax
    je      .Ldone
.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    subl    $1, %eax
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
