# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# Arguments: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# s[j] is updated in the same order over i as the reference code.
# The dot product for q[i] is vectorized over j, so its summation order
# differs from the reference loop. Results may differ in the last bits.

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    movq    8(%rsp), %rax           # rax = r
    pushq   %rbx

    movq    %rdi, %rbx
    andq    $-4, %rbx               # rbx = m rounded down to a multiple of 4

    # ---- s[0..m) = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
.Lz4:
    cmpq    %rbx, %r10
    jae     .Lzt
    vmovupd %ymm0, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lz4
.Lzt:
    cmpq    %rdi, %r10
    jae     .Lzdone
    vmovsd  %xmm0, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lzt
.Lzdone:

    # ---- main loop over rows i ----
    xorq    %r11, %r11              # i = 0
.Li:
    vbroadcastsd (%rax,%r11,8), %ymm2   # r[i]
    vxorpd  %ymm1, %ymm1, %ymm1         # accumulator for q[i]
    xorq    %r10, %r10                  # j = 0
.Lj4:
    cmpq    %rbx, %r10
    jae     .Lred
    vmovupd (%rdx,%r10,8), %ymm3        # A[i*m + j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm4         # r[i] * A
    vaddpd  (%rcx,%r10,8), %ymm4, %ymm4 # s[j] + r[i]*A
    vmovupd %ymm4, (%rcx,%r10,8)
    vmulpd  (%r9,%r10,8), %ymm3, %ymm5  # A * p[j]
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %r10
    jmp     .Lj4
.Lred:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         # low lane = vector partial sum
.Ljt:
    cmpq    %rdi, %r10
    jae     .Ljdone
    vmovsd  (%rdx,%r10,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm4
    vaddsd  (%rcx,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r10,8)
    vmulsd  (%r9,%r10,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    incq    %r10
    jmp     .Ljt
.Ljdone:
    vmovsd  %xmm1, (%r8,%r11,8)         # q[i]
    leaq    (%rdx,%rdi,8), %rdx         # next row of A
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Li

    vzeroupper
    popq    %rbx
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
