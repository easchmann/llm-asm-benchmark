# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           # r pointer
        movq    %rdi, %rax
        andq    $-4, %rax               # m rounded down to multiple of 4

        # ---- s[j] = 0 ----
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r11, %r11
        testq   %rax, %rax
        jz      .Lz_tail
.Lz_vec:
        vmovupd %ymm0, (%rcx,%r11,8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lz_vec
.Lz_tail:
        cmpq    %rdi, %r11
        jae     .Lrows
        vmovsd  %xmm0, (%rcx,%r11,8)
        incq    %r11
        jmp     .Lz_tail

        # ---- loop over rows ----
.Lrows:
        vbroadcastsd (%r10), %ymm1      # r[i] broadcast
        vxorpd  %ymm2, %ymm2, %ymm2     # dot-product accumulator
        xorq    %r11, %r11
        testq   %rax, %rax
        jz      .Lr_reduce
.Lr_vec:
        vmovupd (%rdx,%r11,8), %ymm3            # A[i][j..j+3]
        vmulpd  (%r9,%r11,8), %ymm3, %ymm4      # A * p
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm5             # r[i] * A
        vaddpd  (%rcx,%r11,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rcx,%r11,8)            # s += r[i]*A
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lr_vec
.Lr_reduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2             # scalar sum in xmm2
.Lr_tail:
        cmpq    %rdi, %r11
        jae     .Lr_done
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  (%r9,%r11,8), %xmm3, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm3, %xmm1, %xmm5
        vaddsd  (%rcx,%r11,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%r11,8)
        incq    %r11
        jmp     .Lr_tail
.Lr_done:
        vmovsd  %xmm2, (%r8)                    # q[i]
        addq    $8, %r8
        addq    $8, %r10
        leaq    (%rdx,%rdi,8), %rdx             # next row of A
        decq    %rsi
        jnz     .Lrows

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
