# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s = A^T r   (length m)
#   q = A p     (length n)
#
# SysV: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %rax           # rax = r (advanced per row)

        # ---- zero s[0..m-1] ----
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r10, %r10
        movq    %rdi, %r11
        andq    $-4, %r11               # r11 = m rounded down to a multiple of 4
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%rcx,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lzero_vec
.Lzero_tail:
        cmpq    %rdi, %r10
        jae     .Lzero_done
.Lzero_sc:
        vmovsd  %xmm0, (%rcx,%r10,8)
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lzero_sc
.Lzero_done:

        movq    %rdi, %r10
        andq    $-4, %r10               # r10 = vector limit for j

        # ---- loop over rows i (rsi counts down) ----
.Lrow:
        vbroadcastsd (%rax), %ymm1      # ymm1 = r[i] in every lane
        vxorpd  %ymm2, %ymm2, %ymm2     # running sum for q[i]
        xorq    %r11, %r11              # j = 0
        testq   %r10, %r10
        jz      .Lhsum
.Lvec:
        vmovupd (%rdx,%r11,8), %ymm3            # A[i, j..j+3]
        vmulpd  %ymm3, %ymm1, %ymm4             # A*r[i]
        vaddpd  (%rcx,%r11,8), %ymm4, %ymm4     # s[j] += A*r[i]
        vmovupd %ymm4, (%rcx,%r11,8)
        vmulpd  (%r9,%r11,8), %ymm3, %ymm5      # A*p[j]
        vaddpd  %ymm5, %ymm2, %ymm2             # add to q[i] sum
        addq    $4, %r11
        cmpq    %r10, %r11
        jb      .Lvec
.Lhsum:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[0] = horizontal sum

        cmpq    %rdi, %r11
        jae     .Lrow_done
.Lsc:
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm4
        vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%r11,8)
        vmulsd  (%r9,%r11,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        incq    %r11
        cmpq    %rdi, %r11
        jb      .Lsc
.Lrow_done:
        vmovsd  %xmm2, (%r8)            # q[i] = sum
        addq    $8, %r8
        addq    $8, %rax
        leaq    (%rdx,%rdi,8), %rdx     # next row of A
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
