# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s[j] = sum_i A[i*m + j] * r[i]     (j = 0..m-1)
#   q[i] = sum_j A[i*m + j] * p[j]     (i = 0..n-1)
#
# SysV: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           # r10 = r pointer
        movq    %rdi, %r11
        andq    $-4, %r11               # r11 = m rounded down to a multiple of 4

        # ---- zero s ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz_vec:
        cmpq    %r11, %rax
        jae     .Lz_tail
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lz_vec
.Lz_tail:
        cmpq    %rdi, %rax
        jae     .Lrow
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lz_tail

        # ---- loop over rows i ----
.Lrow:
        vbroadcastsd (%r10), %ymm1      # ymm1 = r[i] in all lanes
        vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = partial sums for q[i]
        xorl    %eax, %eax              # j = 0
.Lv:
        cmpq    %r11, %rax
        jae     .Lhsum
        vmovupd (%rdx,%rax,8), %ymm3    # A[i][j..j+3]
        vmulpd  %ymm3, %ymm1, %ymm4     # A * r[i]
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)    # s[j..j+3] += A * r[i]
        vmulpd  (%r9,%rax,8), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2     # acc += A * p[j..j+3]
        addq    $4, %rax
        jmp     .Lv

.Lhsum:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[0] = sum of the 4 lanes

.Ls:
        cmpq    %rdi, %rax
        jae     .Lstore
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  %xmm3, %xmm1, %xmm4
        vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        incq    %rax
        jmp     .Ls

.Lstore:
        vmovsd  %xmm2, (%r8)            # q[i]
        addq    $8, %r8
        addq    $8, %r10
        leaq    (%rdx,%rdi,8), %rdx     # next row of A
        decq    %rsi
        jnz     .Lrow

        vzeroupper
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
