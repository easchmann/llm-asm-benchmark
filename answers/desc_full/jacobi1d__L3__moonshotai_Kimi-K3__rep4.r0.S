# jacobi1d - 1D Jacobi stencil
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# System V ABI, GNU as, AT&T syntax, AVX.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# One full pass: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3  for i = 1..n-2
# r8  = byte offset of current i (starts at 8)
# r10 = end byte offset of the 4-wide vector part
# r11 = m = n-2 (number of interior elements)
# ymm4 = four copies of 3.0, xmm5 = two copies of 3.0 (low element used scalar)
.macro JACOBI_PASS src, dst
    movl    $8, %r8d
    cmp     %r10, %r8
    jae     2f
1:                                  # 4 elements per iteration
    vmovupd -8(\src,%r8), %ymm0     # src[i-1 .. i+2]
    vmovupd (\src,%r8), %ymm1       # src[i   .. i+3]
    vmovupd 8(\src,%r8), %ymm2      # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (\dst,%r8)
    add     $32, %r8
    cmp     %r10, %r8
    jb      1b
2:                                  # 2 leftover elements, if (m & 2)
    testl   $2, %r11d
    jz      3f
    vmovupd -8(\src,%r8), %xmm0
    vmovupd (\src,%r8), %xmm1
    vmovupd 8(\src,%r8), %xmm2
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vdivpd  %xmm5, %xmm0, %xmm0
    vmovupd %xmm0, (\dst,%r8)
    add     $16, %r8
3:                                  # 1 leftover element, if (m & 1)
    testl   $1, %r11d
    jz      4f
    vmovsd  -8(\src,%r8), %xmm0
    vaddsd  (\src,%r8), %xmm0, %xmm0
    vaddsd  8(\src,%r8), %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (\dst,%r8)
4:
.endm

jacobi1d:
    test    %rdi, %rdi
    jz      .Lret                   # nothing to do if tsteps == 0
    lea     -2(%rsi), %r11          # m = n - 2
    mov     %r11, %r10
    and     $-4, %r10               # m rounded down to a multiple of 4
    lea     8(,%r10,8), %r10        # vector-part end offset = 8 + (m & ~3) * 8
    vmovupd .LC3(%rip), %ymm4
    vmovupd .LC3(%rip), %xmm5
.Ltstep:
    JACOBI_PASS %rdx, %rcx          # B <- avg(A)
    JACOBI_PASS %rcx, %rdx          # A <- avg(B)
    sub     $1, %rdi
    jne     .Ltstep
.Lret:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.LC3:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .section .note.GNU-stack,"",@progbits
