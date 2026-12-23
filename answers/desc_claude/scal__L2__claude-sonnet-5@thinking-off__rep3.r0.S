# void scal(long n, double a, double *x)
# x = a * x, n elements, in place.
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = a
#   rsi = x
#
# Uses AVX/AVX2 instructions, no AVX-512.

    .globl scal
    .text
    .p2align 4
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    # Broadcast scalar a into ymm0
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx          # rcx = n
    xorq    %rax, %rax          # rax = index

    # Process 16 doubles per iteration (4 x ymm of 4 doubles)
    movq    %rcx, %rdx
    andq    $-16, %rdx          # rdx = n rounded down to multiple of 16
    testq   %rdx, %rdx
    jz      .Lblock4_check

.Lblock16:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 64(%rsi,%rax,8), %ymm3
    vmovupd 96(%rsi,%rax,8), %ymm4

    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm1, (%rsi,%rax,8)
    vmovupd %ymm2, 32(%rsi,%rax,8)
    vmovupd %ymm3, 64(%rsi,%rax,8)
    vmovupd %ymm4, 96(%rsi,%rax,8)

    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lblock16

.Lblock4_check:
    movq    %rcx, %rdx
    andq    $-4, %rdx           # rdx = n rounded down to multiple of 4
    cmpq    %rdx, %rax
    jae     .Ltail_check

.Lblock4:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lblock4

.Ltail_check:
    cmpq    %rcx, %rax
    jae     .Ldone

    vextractf128 $0, %ymm0, %xmm5   # low 2 doubles of broadcasted a (scalar a in both lanes)

.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ltail

.Ldone:
    vzeroupper
    ret
