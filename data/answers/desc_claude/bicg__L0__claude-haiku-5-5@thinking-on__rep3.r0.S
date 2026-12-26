    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg r at 8(%rsp) on entry

bicg:
    movq    8(%rsp), %r11           # r pointer (7th argument)
    pushq   %r12
    movq    %rdi, %r12
    andq    $-2, %r12               # largest even count <= m (vector bound)

    # s[0..m) = 0.0
    xorpd   %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero:
    cmpq    %rdi, %rax
    jge     .Lzero_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero
.Lzero_done:

    xorl    %r10d, %r10d            # i = 0
    testq   %rsi, %rsi
    jle     .Lexit

.Louter:
    # s[j] += r[i] * A[i*m + j], vectorized two lanes at a time
    movsd   (%r11), %xmm0
    unpcklpd %xmm0, %xmm0           # xmm0 = {r[i], r[i]}
    xorl    %eax, %eax
.Lvec:
    cmpq    %r12, %rax
    jge     .Ltail
    movupd  (%rdx,%rax,8), %xmm1    # A[row + j .. j+1]
    mulpd   %xmm0, %xmm1            # r[i] * A
    movupd  (%rcx,%rax,8), %xmm2    # s[j .. j+1]
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rcx,%rax,8)
    addq    $2, %rax
    jmp     .Lvec

.Ltail:                              # at most one leftover element
    cmpq    %rdi, %rax
    jge     .Lq_init
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)

.Lq_init:
    # q[i] = sum_j A[i*m + j] * p[j], accumulated in sequential order
    xorpd   %xmm3, %xmm3
    xorl    %eax, %eax
.Lq:
    cmpq    %rdi, %rax
    jge     .Lq_done
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm3
    incq    %rax
    jmp     .Lq
.Lq_done:
    movsd   %xmm3, (%r8)

    # advance to next row / next output elements
    addq    $8, %r8                 # q++
    addq    $8, %r11                # r++
    leaq    (%rdx,%rdi,8), %rdx     # A += m doubles
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Louter

.Lexit:
    popq    %r12
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
