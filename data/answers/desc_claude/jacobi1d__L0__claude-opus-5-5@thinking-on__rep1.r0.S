# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each sweep computes dst[i] = ((src[i-1] + src[i]) + src[i+1]) / 3.0
# for i = 1 .. n-2. It uses 4-wide AVX vectors and finishes with a
# scalar loop for the leftover elements. The addition order and the
# real division by 3.0 match the C code, so results are bit-exact.

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

# r9 = n-1 (exclusive upper bound), ymm0 = {3.0, 3.0, 3.0, 3.0}
.macro SWEEP src, dst
        movq    $1, %rax
1:
        leaq    4(%rax), %r8
        cmpq    %r9, %r8
        ja      2f
        vmovupd -8(\src,%rax,8), %ymm1
        vaddpd  (\src,%rax,8), %ymm1, %ymm1
        vaddpd  8(\src,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (\dst,%rax,8)
        movq    %r8, %rax
        jmp     1b
2:
        cmpq    %r9, %rax
        jae     3f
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
        leaq    -1(%rsi), %r9               # r9 = n - 1
        movabsq $0x4008000000000000, %r10   # bit pattern of 3.0
        vmovq   %r10, %xmm0
        vbroadcastsd %xmm0, %ymm0

.Ltloop:
        SWEEP   %rdx, %rcx                  # B from A
        SWEEP   %rcx, %rdx                  # A from B
        decq    %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
