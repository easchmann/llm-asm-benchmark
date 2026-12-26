# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text

# One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0  for i in [1, n-1)
# Uses: rax (index), r8 = n-1 (end), r9 = n-4 (vector bound), ymm3 = 3.0
.macro PASS src, dst
    movq    $1, %rax
1:
    cmpq    %r9, %rax               # need rax + 4 <= n - 1  <=>  rax < n - 4 + 1 ... (rax <= n-5+... ) see below
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    cmpq    %r8, %rax
    jge     3f
    vmovsd  -8(\src,%rax,8), %xmm0
    vaddsd  (\src,%rax,8), %xmm0, %xmm0
    vaddsd  8(\src,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%rax,8)
    incq    %rax
    jmp     2b
3:
.endm

    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    vbroadcastsd .Lthree(%rip), %ymm3
    leaq    -1(%rsi), %r8           # r8 = n - 1 (exclusive end)
    leaq    -5(%rsi), %r9           # vector iteration allowed while rax <= n - 5
                                    # (rax + 3 <= n - 2, i.e. last written index valid)
.Ltloop:
    PASS    %rdx, %rcx              # B from A
    PASS    %rcx, %rdx              # A from B
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
