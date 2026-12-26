    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.macro SWEEP src, dst
    movq    $1, %rax
1:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    -1(%rsi), %r8           # end index (exclusive) = n-1
    vbroadcastsd .Lthree(%rip), %ymm15
.Louter:
    SWEEP   %rdx, %rcx              # B[i] = (A[i-1]+A[i]+A[i+1])/3
    SWEEP   %rcx, %rdx              # A[i] = (B[i-1]+B[i]+B[i+1])/3
    decq    %rdi
    jnz     .Louter
.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
