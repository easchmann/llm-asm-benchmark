    .text
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
bicg:
    pushq   %rbx
    movq    16(%rsp), %r10          # r

    movq    %rdi, %rbx
    andq    $-4, %rbx               # m4 = m & ~3

    # ---- zero s ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    testq   %rbx, %rbx
    je      .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lz_vec
.Lz_tail:
    cmpq    %rdi, %rax
    jae     .Lz_done
.Lz_sc:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lz_sc
.Lz_done:

    # ---- main loop over rows ----
    xorl    %r11d, %r11d            # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i]
    vxorpd  %ymm0, %ymm0, %ymm0         # q accumulator
    xorl    %eax, %eax                  # j = 0
    testq   %rbx, %rbx
    je      .Lreduce
.Lcol_vec:
    vmovupd (%rdx,%rax,8), %ymm3        # A[i, j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)        # s[j] += A*r[i]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0         # sum += A*p[j]
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lcol_vec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    cmpq    %rdi, %rax
    jae     .Lrow_done
.Lcol_sc:
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lcol_sc
.Lrow_done:
    vmovsd  %xmm0, (%r8,%r11,8)         # q[i]
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
