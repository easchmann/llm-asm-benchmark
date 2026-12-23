# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg r at 8(%rsp) on entry
#
#   s[j] = sum_i A[i*m + j] * r[i]     (j = 0..m-1)
#   q[i] = sum_j A[i*m + j] * p[j]     (i = 0..n-1)

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    movq    8(%rsp), %r10              # r pointer (7th argument, before any push)
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # ---- zero s[0..m-1] ----
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Lzero_pack:
    leaq    2(%rax), %r11
    cmpq    %rdi, %r11
    jg      .Lzero_tail
    movupd  %xmm0, (%rcx,%rax,8)
    movq    %r11, %rax
    jmp     .Lzero_pack
.Lzero_tail:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ---- main loop over rows ----
    movq    %rdi, %r13
    shlq    $3, %r13                   # r13 = row stride in bytes (m*8)
    movq    %rdx, %r12                 # r12 = pointer to current row of A
    xorl    %r11d, %r11d               # r11 = i
.Li_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    movsd   (%r10,%r11,8), %xmm0       # ri = r[i]
    unpcklpd %xmm0, %xmm0              # xmm0 = {ri, ri}
    xorpd   %xmm2, %xmm2               # packed accumulator for q[i]
    xorl    %ebx, %ebx                 # rbx = j

    # packed inner loop: two columns per iteration
.Lj_pack:
    leaq    2(%rbx), %rax
    cmpq    %rdi, %rax
    jg      .Lj_tail
    movupd  (%r12,%rbx,8), %xmm1       # a = A[i][j..j+1]
    movupd  (%r9,%rbx,8), %xmm3        # p[j..j+1]
    mulpd   %xmm1, %xmm3
    addpd   %xmm3, %xmm2               # q accumulation
    movupd  (%rcx,%rbx,8), %xmm4       # s[j..j+1]
    movapd  %xmm1, %xmm5
    mulpd   %xmm0, %xmm5               # a * ri
    addpd   %xmm5, %xmm4
    movupd  %xmm4, (%rcx,%rbx,8)
    movq    %rax, %rbx
    jmp     .Lj_pack

    # scalar tail for the last column when m is odd
.Lj_tail:
    cmpq    %rdi, %rbx
    jge     .Lj_done
    movsd   (%r12,%rbx,8), %xmm1
    movsd   (%r9,%rbx,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2               # only low lane is used here
    movsd   (%rcx,%rbx,8), %xmm4
    movapd  %xmm1, %xmm5
    mulsd   %xmm0, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .Lj_tail
.Lj_done:
    # horizontal sum of xmm2 into low lane
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r8,%r11,8)       # q[i]

    addq    %r13, %r12                 # next row
    incq    %r11
    jmp     .Li_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size  bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
