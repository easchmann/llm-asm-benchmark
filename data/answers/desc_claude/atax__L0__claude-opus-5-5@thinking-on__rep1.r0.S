# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# Uses AVX/AVX2 only (no FMA, no AVX-512).

        .text
        .globl  atax
        .type   atax, @function
atax:
        leaq    (,%rsi,8), %r11          # row stride in bytes = n*8
        movq    %rsi, %rax
        andq    $-4, %rax                # n4 = n & ~3

        # ---- y[j] = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
.Lz4:
        cmpq    %rax, %r10
        jae     .Lz1
        vmovupd %ymm0, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Lz4
.Lz1:
        cmpq    %rsi, %r10
        jae     .Lrow
        vmovsd  %xmm0, (%r8,%r10,8)
        incq    %r10
        jmp     .Lz1

        # ---- loop over rows ----
.Lrow:
        # tmp[i] = dot(A[i,:], x)
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
.Ld4:
        cmpq    %rax, %r10
        jae     .Ldh
        vmovupd (%rdx,%r10,8), %ymm1
        vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Ld4
.Ldh:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
.Ld1:
        cmpq    %rsi, %r10
        jae     .Ldd
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .Ld1
.Ldd:
        vmovsd  %xmm0, (%r9)

        # y[j] += A[i,j] * tmp[i]
        vbroadcastsd %xmm0, %ymm3
        xorq    %r10, %r10
.Ly4:
        cmpq    %rax, %r10
        jae     .Ly1
        vmovupd (%rdx,%r10,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%r8,%r10,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Ly4
.Ly1:
        cmpq    %rsi, %r10
        jae     .Lnext
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r10,8)
        incq    %r10
        jmp     .Ly1
.Lnext:
        addq    %r11, %rdx               # next row of A
        addq    $8, %r9                  # next tmp element
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
