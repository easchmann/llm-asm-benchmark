    .text
    .globl scal
    .type scal, @function
# void scal(long n, double a, double *x)
#   n in %rdi, a in %xmm0, x in %rsi
scal:
    movq        %rdi, %rax
    andq        $-4, %rax           # rax = n & ~3: end of 4-wide vector part
    vbroadcastsd %xmm0, %ymm0       # ymm0 = (a, a, a, a); low lane of xmm0 stays a
    xorl        %ecx, %ecx          # i = 0
    jmp         .Lvec_check

.Lvec_loop:
    vmovupd     (%rsi,%rcx,8), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vmovupd     %ymm1, (%rsi,%rcx,8)
    addq        $4, %rcx
.Lvec_check:
    cmpq        %rax, %rcx
    jb          .Lvec_loop

    jmp         .Ltail_check
.Ltail_loop:
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm0, %xmm1, %xmm1
    vmovsd      %xmm1, (%rsi,%rcx,8)
    incq        %rcx
.Ltail_check:
    cmpq        %rdi, %rcx
    jb          .Ltail_loop

    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
