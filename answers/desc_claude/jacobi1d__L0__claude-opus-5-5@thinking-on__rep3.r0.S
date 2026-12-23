    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0, for i = 1 .. n-2
.macro SWEEP src, dst
    movl    $1, %eax                    # i = 1
1:
    leaq    4(%rax), %r9                # i + 4
    cmpq    %r8, %r9                    # need i+4 <= n-1
    jg      2f
    vmovupd -8(\src,%rax,8), %ymm0
    vaddpd  (\src,%rax,8), %ymm0, %ymm0
    vaddpd  8(\src,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%rax,8)
    movq    %r9, %rax
    jmp     1b
2:
    cmpq    %r8, %rax                   # scalar tail while i < n-1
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
    vbroadcastsd .LC3(%rip), %ymm15     # 3.0 in all lanes
    leaq    -1(%rsi), %r8               # r8 = n - 1 (exclusive end)
.Ltloop:
    SWEEP   %rdx, %rcx                  # B from A
    SWEEP   %rcx, %rdx                  # A from B
    decq    %rdi
    jnz     .Ltloop
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
