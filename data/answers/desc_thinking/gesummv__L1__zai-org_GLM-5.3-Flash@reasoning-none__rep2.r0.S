# -----------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes, for every row i in [0, n):
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# A, B : n x n row-major matrices (element (i,j) at i*n + j)
# tmp, x, y : n element vectors; y is write-only output.
#
# System V AMD64 arguments:
#     %rdi=n   %xmm0=alpha  %xmm1=beta
#     %rsi=A   %rdx=B       %rcx=tmp   %r8=x   %r9=y
#
# Register usage:
#     %rsi, %rdx : running pointers to current row of A / B
#     %rcx, %r9  : running pointers into tmp / y
#     %r8        : x
#     %rbx       : n*8 (bytes per matrix row)
#     %r12       : n   (scalar-tail bound)
#     %rbp       : n & ~3 (4-wide AVX loop bound)
#     %rdi       : rows remaining
#     %r10       : column index j
#     %ymm2/%ymm3: 4-lane partial sums for the A row / B row dot products
#     %xmm0/%xmm1: alpha / beta (kept intact through the whole routine)
# -----------------------------------------------------------------------------
        .text
        .p2align 4
        .globl gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %rbp
        push    %r12

        mov     %rdi, %rbx
        shl     $3, %rbx              # %rbx = n*8: bytes of one matrix row
        mov     %rdi, %r12            # %r12 = n
        mov     %rdi, %rbp
        and     $-4, %rbp             # %rbp = n - n%4 (vector part length)
        test    %rdi, %rdi
        jz      .Ldone                # n >= 1 promised, but stay safe

.Lrow:                                # ------------- one output row -------------
        vxorpd  %ymm2, %ymm2, %ymm2   # 4-lane accumulators for the two dots
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %r10d, %r10d          # j = 0

        cmp     %rbp, %r10
        jae     .Lvec_done

        .p2align 4
.Lvec:                                # 4-wide part: j = 0 .. (n & ~3) - 1
        vmovupd (%r8,  %r10, 8), %ymm4
        vmulpd  (%rsi, %r10, 8), %ymm4, %ymm5
        vmulpd  (%rdx, %r10, 8), %ymm4, %ymm6
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        add     $4, %r10
        cmp     %rbp, %r10
        jb      .Lvec

.Lvec_done:
        vxorpd  %xmm6, %xmm6, %xmm6   # scalar tail sums (at most 3 elements)
        vxorpd  %xmm7, %xmm7, %xmm7
        cmp     %r12, %r10
        jae     .Lreduce

        .p2align 4
.Ltail:                               # j = n&~3 .. n-1
        vmovsd  (%r8,  %r10, 8), %xmm4
        vmulsd  (%rsi, %r10, 8), %xmm4, %xmm5
        vmulsd  (%rdx, %r10, 8), %xmm4, %xmm4
        vaddsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm7, %xmm7
        inc     %r10
        cmp     %r12, %r10
        jb      .Ltail

.Lreduce:                             # horizontal sum of the 4 lanes
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm2, %xmm2   # fold in the scalar tail
        vaddsd  %xmm7, %xmm3, %xmm3

        vmovsd  %xmm2, (%rcx)         # tmp[i] = sum_j A[i][j]*x[j]
        add     $8, %rcx
        vmulsd  %xmm0, %xmm2, %xmm2   # alpha * tmp[i]
        vmulsd  %xmm1, %xmm3, %xmm3   # beta  * (sum_j B[i][j]*x[j])
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)          # y[i]
        add     $8, %r9

        add     %rbx, %rsi            # advance to next row of A
        add     %rbx, %rdx            # advance to next row of B
        dec     %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
