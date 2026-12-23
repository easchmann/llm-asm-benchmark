# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 for i = 1 .. n-2
.macro SWEEP src, dst
    movq    $1, %rax
1:
    cmpq    %r9, %rax               # vector loop while i <= n-5
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm1
    vaddpd  (\src,%rax,8), %ymm1, %ymm1
    vaddpd  8(\src,%rax,8), %ymm1, %ymm1
    vdivpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\dst,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax               # scalar tail while i < n-1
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

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    vbroadcastsd .Lthree(%rip), %ymm0
    leaq    -1(%rsi), %r8           # r8 = n-1 (exclusive end)
    leaq    -5(%rsi), %r9           # r9 = n-5 (last start index for 4-wide)

.Ltloop:
    SWEEP   %rdx, %rcx              # B from A
    SWEEP   %rcx, %rdx              # A from B
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
.Ldone:
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
