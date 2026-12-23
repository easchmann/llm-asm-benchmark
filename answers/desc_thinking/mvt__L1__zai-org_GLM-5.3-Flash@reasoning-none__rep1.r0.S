# =============================================================================
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n + j] * y_1[j]     (row i of A dot y_1)
#   x2[i] += sum_j A[j*n + i] * y_2[j]     (column i of A dot y_2)
#
# A is n x n row-major; x1/x2 accumulate onto their initial values.
# Plain AVX (VEX) only: no FMA, no AVX-512. No calls, no alignment assumptions.
#
# SysV args: %rdi=n  %rsi=x1  %rdx=x2  %rcx=y_1  %r8=y_2  %r9=A
# =============================================================================
        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        push    %rbx

        mov     %rdi, %r11              # row counter = n

        # ---------------- Part 1: x1[i] += A[i][:] . y_1[:] ----------------
        mov     %r9, %r10               # &A[0][0]
.Lrow1:
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm5, %xmm5, %xmm5
        mov     %rcx, %rax              # &y_1[0]

        mov     %rdi, %rbx
        and     $-16, %rbx
        jz      .Lst1
.Lv1:
        vmovupd (%r10), %ymm0
        vmulpd  (%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 32(%r10), %ymm0
        vmulpd  32(%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd 64(%r10), %ymm0
        vmulpd  64(%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd 96(%r10), %ymm0
        vmulpd  96(%rax), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        add     $128, %r10
        add     $128, %rax
        sub     $16, %rbx
        jnz     .Lv1
.Lst1:
        mov     %rdi, %rbx
        and     $15, %rbx
        jz      .Lhs1
.Ls1:
        vmovsd  (%r10), %xmm0
        vmulsd  (%rax), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm5, %xmm5
        add     $8, %r10
        add     $8, %rax
        dec     %rbx
        jnz     .Ls1
.Lhs1:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  (%rsi), %xmm1, %xmm1    # add initial x1[i]
        vmovsd  %xmm1, (%rsi)           # store x1[i]
        add     $8, %rsi
        dec     %r11
        jnz     .Lrow1

        # -------- Part 2: x2[0..n-1] += y_2[j] * A[j][0..n-1] per row -------
        mov     %r9, %r10               # &A[0][0]
        mov     %rdi, %r11              # reset row counter = n
.Lrow2:
        vbroadcastsd (%r8), %ymm0       # y_2[j]
        mov     %rdx, %rax              # &x2[0]

        mov     %rdi, %rbx
        and     $-16, %rbx
        jz      .Lst2
.Lv2:
        vmovupd (%rax), %ymm1
        vmulpd  (%r10), %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        vmovupd 32(%rax), %ymm2
        vmulpd  32(%r10), %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rax)
        vmovupd 64(%rax), %ymm3
        vmulpd  64(%r10), %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, 64(%rax)
        vmovupd 96(%rax), %ymm4
        vmulpd  96(%r10), %ymm4, %ymm4
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, 96(%rax)
        add     $128, %rax
        add     $128, %r10
        sub     $16, %rbx
        jnz     .Lv2
.Lst2:
        mov     %rdi, %rbx
        and     $15, %rbx
        jz      .Lnxt2
.Ls2:
        vmovsd  (%rax), %xmm1
        vmulsd  (%r10), %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        add     $8, %rax
        add     $8, %r10
        dec     %rbx
        jnz     .Ls2
.Lnxt2:
        add     $8, %r8                 # advance &y_2[j]
        dec     %r11
        jnz     .Lrow2

        vzeroupper
        pop     %rbx
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
