.globl scal
.text

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x

scal:
    testq   %rdi, %rdi
    jle     .Ldone              # n <= 0, nothing to do (n≥1 per spec, but safe)

    vbroadcastsd %xmm0, %ymm0   # broadcast scalar a into all 4 doubles of ymm0

    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # number of 4-element vectors
    jz      .Lscalar_tail       # if n < 4, go scalar

    xorl    %eax, %eax          # i = 0
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lloop4

    # tail handling for leftover 0..3 elements
.Lscalar_tail:
    movq    %rdi, %rcx
    andq    $3, %rcx            # rcx = n % 4
    jz      .Ldone

    # pointer arithmetic: add index = (n - rcx) * 8 to x
    movq    %rdi, %rax
    subq    %rcx, %rax
    leaq    (%rsi,%rax,8), %rdx

.Lloop1:
    movsd   (%rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lloop1

.Ldone:
    vzeroupper
    ret
