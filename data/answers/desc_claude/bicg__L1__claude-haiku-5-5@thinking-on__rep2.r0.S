# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV AMD64 ABI:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) on entry = r
#
# Algorithm (single fused pass over each row of A):
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       ri = r[i]; acc = 0
#       for j in 0..m-1:
#           a = A[i*m + j]
#           acc  += a * p[j]
#           s[j] += ri * a
#       q[i] = acc

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        movq    8(%rsp), %r10           # r pointer (load before pushes)

        pushq   %r12
        pushq   %r13

        # ---- zero s[0..m-1] ----
        movq    %rdi, %r12
        andq    $-4, %r12               # vector bound (m rounded down to 4)
        xorl    %eax, %eax              # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0
.Lzero4:
        cmpq    %r12, %rax
        jae     .Lzero1
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
.Lzero1:
        cmpq    %rdi, %rax
        jae     .Lzero_done
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero1
.Lzero_done:

        # ---- main loop ----
        movq    %rdi, %r13
        shlq    $3, %r13                # r13 = row stride in bytes (m * 8)
        movq    %rdi, %r12
        andq    $-4, %r12               # vector bound
        xorl    %r11d, %r11d            # i = 0

.Lrow:
        cmpq    %rsi, %r11
        jae     .Ldone

        vmovsd  (%r10,%r11,8), %xmm1    # ri = r[i]
        vbroadcastsd %xmm1, %ymm1       # ymm1 = {ri, ri, ri, ri}
        vxorpd  %ymm2, %ymm2, %ymm2     # 4-lane accumulator for q[i]
        xorl    %eax, %eax              # j = 0

.Lcol4:
        cmpq    %r12, %rax
        jae     .Lcol1
        vmovupd (%rdx,%rax,8), %ymm3    # a[j..j+3]
        vmovupd (%r9,%rax,8), %ymm4     # p[j..j+3]
        vmulpd  %ymm3, %ymm4, %ymm4     # a * p
        vaddpd  %ymm4, %ymm2, %ymm2     # acc += a * p
        vmulpd  %ymm1, %ymm3, %ymm5     # ri * a
        vmovupd (%rcx,%rax,8), %ymm6    # s[j..j+3]
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%rcx,%rax,8)    # s[j..j+3] += ri * a
        addq    $4, %rax
        jmp     .Lcol4

.Lcol1:
        # Horizontal reduction of the 4-lane accumulator into xmm2[0].
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     # {l0+l2, l1+l3}
        vhaddpd %xmm2, %xmm2, %xmm2     # low lane = total
.Lcol1_loop:
        cmpq    %rdi, %rax
        jae     .Lcol_done
        vmovsd  (%rdx,%rax,8), %xmm3    # a
        vmovsd  (%r9,%rax,8), %xmm4     # p[j]
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     # acc += a * p[j]
        vmulsd  %xmm1, %xmm3, %xmm5     # ri * a
        vmovsd  (%rcx,%rax,8), %xmm6    # s[j]
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%rax,8)    # s[j] += ri * a
        incq    %rax
        jmp     .Lcol1_loop

.Lcol_done:
        vmovsd  %xmm2, (%r8,%r11,8)     # q[i] = acc

        addq    %r13, %rdx              # next row of A
        incq    %r11
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
