    .text
    .globl bicg
    .type bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10          # r
    pushq   %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx              # m rounded down to multiple of 4

    # ---- s[j] = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz_vec:
    cmpq    %rbx, %rax
    jae     .Lz_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lz_vec
.Lz_tail:
    cmpq    %rdi, %rax
    jae     .Lz_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:

    # ---- main loop over rows ----
    xorq    %r11, %r11             # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2         # acc for q[i]
    xorl    %eax, %eax                  # j = 0
.Lvec:
    cmpq    %rbx, %rax
    jae     .Lred
    vmovupd (%rdx,%rax,8), %ymm3        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)        # s[j] += A*r[i]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2         # acc += A*p[j]
    addq    $4, %rax
    jmp     .Lvec
.Lred:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
.Lsc:
    cmpq    %rdi, %rax
    jae     .Lrow_end
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Lsc
.Lrow_end:
    vmovsd  %xmm2, (%r8,%r11,8)         # q[i] = acc
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
