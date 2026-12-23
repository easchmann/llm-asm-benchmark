# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# Uses AVX/AVX2 only (no FMA, no AVX-512).

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        movq    %rsi, %r11
        andq    $-4, %r11               # r11 = n rounded down to multiple of 4

        # ---- y[j] = 0 for all j ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
        cmpq    %r11, %rax
        jae     .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lzero_vec
.Lzero_tail:
        cmpq    %rsi, %rax
        jae     .Lrow
.Lzero_scalar:
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lzero_scalar

        # ---- loop over rows ----
        .p2align 4
.Lrow:
        # tmp[i] = sum_j A[i][j] * x[j]
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
        cmpq    %r11, %rax
        jae     .Ldot_reduce
.Ldot_vec:
        vmovupd (%rdx,%rax,8), %ymm1
        vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Ldot_vec
.Ldot_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        cmpq    %rsi, %rax
        jae     .Ldot_done
.Ldot_scalar:
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Ldot_scalar
.Ldot_done:
        vmovsd  %xmm0, (%r9)
        vbroadcastsd %xmm0, %ymm2

        # y[j] += A[i][j] * tmp[i]
        xorl    %eax, %eax
        cmpq    %r11, %rax
        jae     .Lupd_tail
.Lupd_vec:
        vmovupd (%rdx,%rax,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r8,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lupd_vec
.Lupd_tail:
        cmpq    %rsi, %rax
        jae     .Lrow_next
.Lupd_scalar:
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r8,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lupd_scalar

.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx     # next row of A
        addq    $8, %r9                 # next tmp element
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
