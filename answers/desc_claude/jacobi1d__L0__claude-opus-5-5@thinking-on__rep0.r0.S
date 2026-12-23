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
    movq    $1, %r8
1:
    cmpq    %r10, %r8
    jge     2f
    vmovupd -8(\src,%r8,8), %ymm0
    vaddpd  (\src,%r8,8), %ymm0, %ymm0
    vaddpd  8(\src,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8,8)
    addq    $4, %r8
    jmp     1b
2:
    cmpq    %r9, %r8
    jge     3f
    vmovsd  -8(\src,%r8,8), %xmm0
    vaddsd  (\src,%r8,8), %xmm0, %xmm0
    vaddsd  8(\src,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8,8)
    incq    %r8
    jmp     2b
3:
.endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    vbroadcastsd .Lthree(%rip), %ymm3
    leaq    -1(%rsi), %r9          # scalar limit: i < n-1
    leaq    -4(%rsi), %r10         # vector limit: i < n-4  (i+3 <= n-2)
    xorq    %r11, %r11             # t = 0
.Ltloop:
    SWEEP   %rdx, %rcx             # B from A
    SWEEP   %rcx, %rdx             # A from B
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Ltloop
.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
