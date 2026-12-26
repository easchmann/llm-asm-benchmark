    .text
    .globl  scal
    .type   scal, @function
# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # broadcast a into all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # rcx = n rounded down to a multiple of 4 (element count for the vector loop)
    movq            %rdi, %rcx
    andq            $-4, %rcx
    xorl            %eax, %eax          # i = 0

.Lloop_vec:
    cmpq            %rcx, %rax
    jae             .Ltail
    vmovupd         (%rsi,%rax,8), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rax,8)
    addq            $4, %rax
    jmp             .Lloop_vec

.Ltail:
    # handle remaining 1..3 elements with scalar double arithmetic
    cmpq            %rdi, %rax
    jae             .Ldone
    vmulsd          (%rsi,%rax,8), %xmm0, %xmm1
    vmovsd          %xmm1, (%rsi,%rax,8)
    addq            $1, %rax
    jmp             .Ltail

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
