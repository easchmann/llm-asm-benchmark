# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns xmm0

.globl dot
.type dot, @function

dot:
    xorpd   %xmm0, %xmm0        # scalar accumulator (used for remainder)
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator 1
    xorq    %rcx, %rcx          # index

    movq    %rdi, %rax
    shrq    $3, %rax            # number of 8-element chunks
    testq   %rax, %rax
    jz      .Ltail_setup

.Lloop8:
    vmovupd (%rsi,%rcx,8), %ymm3
    vmovupd 32(%rsi,%rcx,8), %ymm4
    vmovupd (%rdx,%rcx,8), %ymm5
    vmovupd 32(%rdx,%rcx,8), %ymm6
    vfmadd231pd %ymm5, %ymm3, %ymm1
    vfmadd231pd %ymm6, %ymm4, %ymm2
    addq    $8, %rcx
    decq    %rax
    jnz     .Lloop8

.Ltail_setup:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm3
    movsd   (%rdx,%rcx,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
