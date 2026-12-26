    .file "jacobi1d.S"
    .text

# SWEEP src, dst
#   for (i = 1; i < n-1; i++) dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
# Uses %rsi = n (preserved), %ymm3 = broadcast(3.0) (preserved).
# Clobbers %r8, %r9, %r10, %ymm0-%ymm2, %xmm0-%xmm2.
# Four elements per AVX iteration, scalar tail for the remainder.
# Operation order ((a + b) + c) / 3.0 and divide (not multiply by 1/3)
# matches the C expression exactly, lane by lane.
    .macro SWEEP src, dst
    movq    $1, %r8                 # i = 1
    leaq    -1(%rsi), %r9           # limit = n - 1 (exclusive upper bound)
    leaq    -4(%r9), %r10           # last i for which i+3 < limit: i <= limit-4

1:  # vector loop
    cmpq    %r10, %r8
    jg      2f
    vmovupd -8(\src,%r8,8), %ymm0   # src[i-1 .. i+2]
    vmovupd (\src,%r8,8), %ymm1     # src[i   .. i+3]
    vmovupd 8(\src,%r8,8), %ymm2    # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0     # (src[i-1] + src[i])
    vaddpd  %ymm2, %ymm0, %ymm0     # ... + src[i+1]
    vdivpd  %ymm3, %ymm0, %ymm0     # ... / 3.0
    vmovupd %ymm0, (\dst,%r8,8)
    addq    $4, %r8
    jmp     1b

2:  # scalar tail
    cmpq    %r9, %r8
    jge     4f
3:
    vmovsd  -8(\src,%r8,8), %xmm0
    vmovsd  (\src,%r8,8), %xmm1
    vmovsd  8(\src,%r8,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8,8)
    incq    %r8
    cmpq    %r9, %r8
    jl      3b
4:
    .endm

    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
jacobi1d:
    testq   %rdi, %rdi
    jle     9f
    cmpq    $3, %rsi                # n < 3 is outside the contract; do nothing
    jl      9f

    vbroadcastsd .LC3(%rip), %ymm3  # ymm3 = {3.0, 3.0, 3.0, 3.0}

.Ltime:
    SWEEP   %rdx, %rcx              # B from A
    SWEEP   %rcx, %rdx              # A from B
    decq    %rdi
    jnz     .Ltime

9:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
