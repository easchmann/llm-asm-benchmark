# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s = A^T * r   (s has m elements)
#   q = A   * p   (q has n elements)
#   A is n x m, row-major.
#
# Registers:
#   rdi = m, rsi = n (row counter), rdx = current row of A,
#   rcx = s, r8 = q (advanced), r9 = p, r10 = r (advanced),
#   r11 = m rounded down to a multiple of 4, rax = column index

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           # r pointer (7th argument)

        movq    %rdi, %r11
        andq    $-4, %r11               # m4 = m & ~3

        # ---- s[0..m-1] = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz4:
        cmpq    %r11, %rax
        jge     .Lz1
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lz1:
        cmpq    %rdi, %rax
        jge     .Lrow
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lz1

        # ---- main loop over rows ----
.Lrow:
        vbroadcastsd (%r10), %ymm1      # r[i] in all lanes
        vxorpd  %ymm2, %ymm2, %ymm2     # acc for q[i]
        xorl    %eax, %eax
.Lj4:
        cmpq    %r11, %rax
        jge     .Lj4done
        vmovupd (%rdx,%rax,8), %ymm3            # A[i][j..j+3]
        vmulpd  %ymm1, %ymm3, %ymm4             # A * r[i]
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm4     # + s[j..]
        vmovupd %ymm4, (%rcx,%rax,8)
        vmulpd  (%r9,%rax,8), %ymm3, %ymm5      # A * p[j..]
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lj4
.Lj4done:
        # horizontal reduce ymm2 -> xmm2[0]
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
.Lj1:
        cmpq    %rdi, %rax
        jge     .Lrowdone
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm4
        vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        incq    %rax
        jmp     .Lj1
.Lrowdone:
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
