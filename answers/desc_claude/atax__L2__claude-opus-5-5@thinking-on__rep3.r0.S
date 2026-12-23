# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        movq    %rsi, %r11
        andq    $-4, %r11               # r11 = n & ~3
        movq    %rsi, %rbx
        andq    $-8, %rbx               # rbx = n & ~7

        # ---- y = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lzero_vec:
        cmpq    %r11, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rsi, %rax
        jae     .Lzero_done
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero_tail
.Lzero_done:

        xorl    %r10d, %r10d            # i = 0
.Lrow:
        # ---- t = dot(A_row, x) ----
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax
.Ldot8:
        cmpq    %rbx, %rax
        jae     .Ldot4
        vmovupd (%rdx,%rax,8), %ymm3
        vmovupd 32(%rdx,%rax,8), %ymm5
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    $8, %rax
        jmp     .Ldot8
.Ldot4:
        cmpq    %r11, %rax
        jae     .Ldot_red
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
.Ldot_red:
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
.Ldot_tail:
        cmpq    %rsi, %rax
        jae     .Ldot_done
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %rax
        jmp     .Ldot_tail
.Ldot_done:
        vmovsd  %xmm1, (%r9,%r10,8)     # tmp[i] = t

        # ---- y += t * A_row ----
        vbroadcastsd %xmm1, %ymm4
        xorl    %eax, %eax
.Laxpy_vec:
        cmpq    %r11, %rax
        jae     .Laxpy_tail
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm3
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Laxpy_vec
.Laxpy_tail:
        cmpq    %rsi, %rax
        jae     .Laxpy_done
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm3
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        jmp     .Laxpy_tail
.Laxpy_done:

        leaq    (%rdx,%rsi,8), %rdx     # advance to next row
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        popq    %rbx
        vzeroupper
        ret
        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
