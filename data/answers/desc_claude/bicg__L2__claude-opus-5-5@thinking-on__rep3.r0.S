    .text
    .globl  bicg
    .type   bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
bicg:
    movq    8(%rsp), %r10           # r
    pushq   %rbx

    # zero s[0..m)
    xorl    %eax, %eax
.Lzero:
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzero

    leaq    -3(%rdi), %rbx          # vector loop bound: j < m-3
    xorl    %r11d, %r11d            # i = 0
.Lrow:
    vbroadcastsd (%r10,%r11,8), %ymm1   # r[i]
    vxorpd  %ymm2, %ymm2, %ymm2         # acc for q[i]
    xorl    %eax, %eax                  # j = 0
.Lvec:
    cmpq    %rbx, %rax
    jge     .Lvec_done
    vmovupd (%rdx,%rax,8), %ymm3        # A[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)        # s[j] += A*r[i]
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2         # acc += A*p[j]
    addq    $4, %rax
    jmp     .Lvec
.Lvec_done:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # scalar sum in low lane
.Ltail:
    cmpq    %rdi, %rax
    jge     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail
.Lrow_done:
    vmovsd  %xmm2, (%r8,%r11,8)         # q[i]
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
