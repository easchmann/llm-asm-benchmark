# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Computes y = A^T (A x).
# Arguments (System V): rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

        .text
        .globl  atax
        .type   atax, @function
atax:
        # r10 = n rounded down to a multiple of 4
        movq    %rsi, %r10
        andq    $-4, %r10

        # ---- y = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz4:
        cmpq    %r10, %rax
        jae     .Lz1
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lz1:
        cmpq    %rsi, %rax
        jae     .Lrow
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lz1

        # ---- per row: t = dot(A[i,:], x); tmp[i] = t; y += t * A[i,:] ----
.Lrow:
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax
.Ld4:
        cmpq    %r10, %rax
        jae     .Ldh
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
        jmp     .Ld4
.Ldh:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
.Ld1:
        cmpq    %rsi, %rax
        jae     .Ldd
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %rax
        jmp     .Ld1
.Ldd:
        vmovsd  %xmm1, (%r9)
        addq    $8, %r9

        vbroadcastsd %xmm1, %ymm1
        xorl    %eax, %eax
.La4:
        cmpq    %r10, %rax
        jae     .La1
        vmulpd  (%rdx,%rax,8), %ymm1, %ymm3
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .La4
.La1:
        cmpq    %rsi, %rax
        jae     .Lnext
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm3
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        jmp     .La1
.Lnext:
        leaq    (%rdx,%rsi,8), %rdx
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
