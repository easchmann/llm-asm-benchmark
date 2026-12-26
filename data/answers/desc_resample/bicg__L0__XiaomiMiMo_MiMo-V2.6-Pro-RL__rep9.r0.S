# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r);
#
# A is an n x m matrix, row major:  A(i,j) = A[i*m + j]
#
#   for (i = 0; i < m; i++)  s[i] = 0.0;
#   for (i = 0; i < n; i++) {
#       q[i] = 0.0;
#       for (j = 0; j < m; j++) {
#           s[j] = s[j] + r[i]*A[i*m + j];
#           q[i] = q[i] + A[i*m + j]*p[j];
#       }
#   }
#
# GNU as, AT&T syntax, x86-64 System V.  Uses AVX (and AVX2-capable
# machines run it fine) - no AVX-512.  No calls are made and no
# callee-saved registers are touched, so the stack is never modified;
# the 7th argument therefore still lives at 8(%rsp).
#
# The s[] update is element-wise independent, so it is performed
# exactly as in the source (mul then add, in increasing i order) with
# SIMD vectors over j.  The reduction of each row for q[i] uses SIMD
# partial sums (and a scalar tail), which reorders floating point
# additions within a row but not across rows.

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        # arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
        mov     %rsi, %rax            # rax = n
        mov     %rcx, %r11            # r11 = s (scratch)
        mov     %rdi, %rcx            # rcx = m
        mov     %r11, %rdi            # rdi = s
        mov     %r9,  %rsi            # rsi = p
        mov     8(%rsp), %r9          # r9  = r
        # rdx = A, r8 = q (unchanged)

        # ---------------- s[0..m) = 0 ----------------
        vpxor   %ymm0, %ymm0, %ymm0
        xor     %r10d, %r10d
        mov     %rcx, %r11            # remaining = m
        cmp     $4, %r11
        jb      .Lzero_tail
        .p2align 4
.Lzero4:
        vmovupd %ymm0, (%rdi,%r10,8)
        add     $4, %r10
        sub     $4, %r11
        cmp     $4, %r11
        jae     .Lzero4
.Lzero_tail:
        test    %r11, %r11
        jz      .Lrow
.Lzero1:
        vmovsd  %xmm0, (%rdi,%r10,8)
        inc     %r10
        dec     %r11
        jnz     .Lzero1

        # ---------------- main loop over rows ----------------
        .p2align 4
.Lrow:
        vbroadcastsd (%r9), %ymm0     # ymm0 = r[i] in all lanes
        vpxor   %ymm9,  %ymm9,  %ymm9  # q accumulators
        vpxor   %ymm10, %ymm10, %ymm10
        vpxor   %ymm11, %ymm11, %ymm11
        vpxor   %ymm12, %ymm12, %ymm12 # scalar tail accumulator
        xor     %r10d, %r10d           # j
        mov     %rcx, %r11             # remaining = m

        cmp     $8, %r11
        jb      .Lchk4
        .p2align 4
.Lvec8:
        vmovupd (%rdi,%r10,8),   %ymm1     # s[j..j+3]
        vmovupd 32(%rdi,%r10,8), %ymm2     # s[j+4..j+7]
        vmovupd (%rdx,%r10,8),   %ymm3     # A[i,j..j+3]
        vmovupd 32(%rdx,%r10,8), %ymm4     # A[i,j+4..j+7]
        vmulpd  %ymm0, %ymm3, %ymm5        # r[i]*A
        vmulpd  %ymm0, %ymm4, %ymm6
        vaddpd  %ymm1, %ymm5, %ymm1        # s + r[i]*A
        vaddpd  %ymm2, %ymm6, %ymm2
        vmovupd %ymm1, (%rdi,%r10,8)
        vmovupd %ymm2, 32(%rdi,%r10,8)
        vmovupd (%rsi,%r10,8),   %ymm7     # p[j..j+3]
        vmovupd 32(%rsi,%r10,8), %ymm8     # p[j+4..j+7]
        vmulpd  %ymm3, %ymm7, %ymm5        # A*p
        vmulpd  %ymm4, %ymm8, %ymm6
        vaddpd  %ymm5, %ymm9,  %ymm9
        vaddpd  %ymm6, %ymm10, %ymm10
        add     $8, %r10
        sub     $8, %r11
        cmp     $8, %r11
        jae     .Lvec8

.Lchk4:
        cmp     $4, %r11
        jb      .Lscal
        vmovupd (%rdi,%r10,8), %ymm1
        vmovupd (%rdx,%r10,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm5
        vaddpd  %ymm1, %ymm5, %ymm1
        vmovupd %ymm1, (%rdi,%r10,8)
        vmovupd (%rsi,%r10,8), %ymm7
        vmulpd  %ymm3, %ymm7, %ymm5
        vaddpd  %ymm5, %ymm11, %ymm11
        add     $4, %r10
        sub     $4, %r11

.Lscal:
        test    %r11, %r11
        jz      .Lred
.Lscal_loop:
        vmovsd  (%rdx,%r10,8), %xmm13      # A[i,j]
        vmulsd  %xmm0, %xmm13, %xmm14      # r[i]*A[i,j]
        vaddsd  (%rdi,%r10,8), %xmm14, %xmm14
        vmovsd  %xmm14, (%rdi,%r10,8)      # s[j] updated
        vmulsd  (%rsi,%r10,8), %xmm13, %xmm14  # A[i,j]*p[j]
        vaddsd  %xmm12, %xmm14, %xmm12
        inc     %r10
        dec     %r11
        jnz     .Lscal_loop

        # ------------- horizontal reduction of q[i] -------------
.Lred:
        vextractf128 $1, %ymm9, %xmm13
        vaddpd  %xmm13, %xmm9, %xmm9
        vextractf128 $1, %ymm10, %xmm13
        vaddpd  %xmm13, %xmm10, %xmm10
        vaddpd  %xmm10, %xmm9, %xmm9
        vextractf128 $1, %ymm11, %xmm13
        vaddpd  %xmm13, %xmm11, %xmm11
        vaddpd  %xmm11, %xmm9, %xmm9       # two partial sums left
        vaddsd  %xmm12, %xmm9, %xmm9       # scalar tail
        vpermilpd $1, %xmm9, %xmm13        # swap lanes
        vaddsd  %xmm13, %xmm9, %xmm9       # total in lane 0
        vmovsd  %xmm9, (%r8)               # q[i]

        add     $8, %r8                    # next q
        add     $8, %r9                    # next r
        lea     (%rdx,%rcx,8), %rdx        # next row of A (m doubles)
        dec     %rax
        jnz     .Lrow

        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
