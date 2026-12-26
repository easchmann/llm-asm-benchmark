# =============================================================================
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n + j] * y_1[j]     (row i of A dot y_1)
#   x2[i] += sum_j A[j*n + i] * y_2[j]     (column i of A dot y_2)
#
# A is n x n row-major; x1/x2 accumulate onto their initial values.
# Plain AVX (VEX) only: no FMA, no AVX-512. Vector memory traffic is done
# with vmovupd/vmovsd/broadcast loads (no alignment assumed). No calls.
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
        mov     %r9, %r10               # %r10 -> current row of A
.Lrow1:
        vxorpd  %ymm1, %ymm1, %ymm1     # 4 vector accumulators
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for the tail
        mov     %rcx, %rax              # %rax -> y_1[j]

        mov     %rdi, %rbx              # body length, multiple of 16 elems
        and     $-16, %rbx
        jz      .Lst1
.Lv1:
        vmovupd (%r10), %ymm0           # A[i][j .. j+3]
        vmovupd (%rax), %ymm6           # y_1[j .. j+3]
        vmulpd  %ymm6, %ymm0, %ymm0     # A * y_1
        vaddpd  %ymm0, %ymm1, %ymm1     # acc +=

        vmovupd 32(%r10), %ymm0
        vmovupd 32(%rax), %ymm6
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2

        vmovupd 64(%r10), %ymm0
        vmovupd 64(%rax), %ymm6
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3

        vmovupd 96(%r10), %ymm0
        vmovupd 96(%rax), %ymm6
        vmulpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        add     $128, %r10
        add     $128, %rax
        sub     $16, %rbx
        jnz     .Lv1
.Lst1:
        mov     %rdi, %rbx              # tail length = n mod 16
        and     $15, %rbx
        jz      .Lhs1
.Ls1:
        vmovsd  (%r10), %xmm0           # A[i][j]
        vmulsd  (%rax), %xmm0, %xmm0    # * y_1[j]
        vaddsd  %xmm0, %xmm5, %xmm5     # acc +=
        add     $8, %r10
        add     $8, %rax
        dec     %rbx
        jnz     .Ls1
.Lhs1:
        vaddpd  %ymm2, %ymm1, %ymm1     # horizontal sum of the
        vaddpd  %ymm4, %ymm3, %ymm3     # 4 vector accumulators
        vaddpd  %ymm3, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm0
        vaddpd  %xmm0, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1     # total in the low double
        vaddsd  %xmm5, %xmm1, %xmm1     # + tail sum
        vaddsd  (%rsi), %xmm1, %xmm1    # + initial x1[i]
        vmovsd  %xmm1, (%rsi)           # store x1[i]
        add     $8, %rsi
        dec     %r11
        jnz     .Lrow1

        # -------- Part 2: x2[0..n-1] += A[j][:] * y_2[j], for each j --------
        # Column i of A is done row by row: broadcast y_2[j], multiply the
        # whole row of A by it, and add onto x2 in place.  Each element's
        # summation order over j matches the scalar definition exactly.
        mov     %r9, %r10               # %r10 -> current row j of A
        mov     %rdi, %r11              # row counter = n
.Lrow2:
        vbroadcastsd (%r8), %ymm0       # y_2[j] in all lanes
        mov     %rdx, %rax              # %rax -> x2[i]

        mov     %rdi, %rbx              # body length, multiple of 16 elems
        and     $-16, %rbx
        jz      .Lst2
.Lv2:
        vmovupd (%r10), %ymm1           # A[j][i .. i+3]
        vmulpd  %ymm0, %ymm1, %ymm1     # * y_2[j]
        vmovupd (%rax), %ymm2           # x2[i .. i+3]
        vaddpd  %ymm2, %ymm1, %ymm1     # + x2
        vmovupd %ymm1, (%rax)           # store back

        vmovupd 32(%r10), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd 32(%rax), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rax)

        vmovupd 64(%r10), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vmovupd 64(%rax), %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmovupd %ymm5, 64(%rax)

        vmovupd 96(%r10), %ymm7
        vmulpd  %ymm0, %ymm7, %ymm7
        vmovupd 96(%rax), %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7
        vmovupd %ymm7, 96(%rax)

        add     $128, %rax
        add     $128, %r10
        sub     $16, %rbx
        jnz     .Lv2
.Lst2:
        mov     %rdi, %rbx              # tail length = n mod 16
        and     $15, %rbx
        jz      .Lnxt2
.Ls2:
        vmulsd  (%r10), %xmm0, %xmm1    # y_2[j] * A[j][i]
        vaddsd  (%rax), %xmm1, %xmm1    # + x2[i]
        vmovsd  %xmm1, (%rax)           # store x2[i]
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
