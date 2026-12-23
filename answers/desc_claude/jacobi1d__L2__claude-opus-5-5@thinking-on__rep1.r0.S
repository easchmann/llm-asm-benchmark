# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text

# One stencil sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3
# for 1 <= i < r9, where r9 = n-1.
.macro SWEEP src, dst
    movq    $1, %rax
1:
    leaq    4(%rax), %r10
    cmpq    %r9, %r10
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm1
    vaddpd  (\src,%rax,8), %ymm1, %ymm1
    vaddpd  8(\src,%rax,8), %ymm1, %ymm1
    vdivpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    movq    %r10, %rax
    jmp     1b
2:
    cmpq    %r9, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm1
    vaddsd  (\src,%rax,8), %xmm1, %xmm1
    vaddsd  8(\src,%rax,8), %xmm1, %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (\dst,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    -1(%rsi), %r9               # r9 = n-1 (exclusive upper bound)
    cmpq    $1, %r9
    jle     .Ldone
    vbroadcastsd .Lthree(%rip), %ymm0

    movq    %rdi, %r8                   # step counter
.Lstep:
    SWEEP   %rdx, %rcx                  # B = stencil(A)
    SWEEP   %rcx, %rdx                  # A = stencil(B)
    decq    %r8
    jnz     .Lstep

    vzeroupper
.Ldone:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
