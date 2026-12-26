# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V AMD64 ABI:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
#   r is the 7th argument, passed on the stack at 8(%rsp) on entry.

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        mov     8(%rsp), %r10           # r (7th argument)
        push    %r12
        push    %r13

        # ---- s[0..m) = 0 ----
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax              # j = 0
        lea     -1(%rdi), %r11          # pair loop while j < m-1
.Lzero_vec:
        cmp     %r11, %rax
        jge     .Lzero_tail
        movupd  %xmm0, (%rcx,%rax,8)
        add     $2, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmp     %rdi, %rax
        jge     .Lzero_done
        movsd   %xmm0, (%rcx,%rax,8)
        inc     %rax
        jmp     .Lzero_tail
.Lzero_done:

        # ---- main loop over rows i ----
        xor     %r12, %r12              # i = 0
.Lrow:
        cmp     %rsi, %r12
        jge     .Ldone

        movsd   (%r10,%r12,8), %xmm8    # ri = r[i]
        unpcklpd %xmm8, %xmm8           # broadcast ri to both lanes

        mov     %r12, %rax
        imul    %rdi, %rax              # i * m
        lea     (%rdx,%rax,8), %r13     # row = A + i*m

        xorpd   %xmm9, %xmm9            # q accumulator (vector)
        xor     %eax, %eax              # j = 0
        lea     -1(%rdi), %r11          # pair loop while j < m-1

.Lvec:
        cmp     %r11, %rax
        jge     .Lvec_tail
        movupd  (%r13,%rax,8), %xmm0    # A[i][j..j+1]
        movupd  (%rcx,%rax,8), %xmm1    # s[j..j+1]
        movupd  (%r9,%rax,8), %xmm2     # p[j..j+1]

        movapd  %xmm8, %xmm3
        mulpd   %xmm0, %xmm3            # ri * A
        addpd   %xmm3, %xmm1            # s += ri * A
        movupd  %xmm1, (%rcx,%rax,8)

        mulpd   %xmm2, %xmm0            # A * p
        addpd   %xmm0, %xmm9            # q partial sums

        add     $2, %rax
        jmp     .Lvec

.Lvec_tail:
        cmp     %rdi, %rax
        jge     .Lvec_done
        movsd   (%r13,%rax,8), %xmm0    # A[i][j]
        movsd   (%rcx,%rax,8), %xmm1    # s[j]
        movsd   (%r9,%rax,8), %xmm2     # p[j]

        movapd  %xmm8, %xmm3
        mulsd   %xmm0, %xmm3            # ri * A
        addsd   %xmm3, %xmm1            # s += ri * A
        movsd   %xmm1, (%rcx,%rax,8)

        mulsd   %xmm2, %xmm0            # A * p
        addsd   %xmm0, %xmm9            # q += A * p

        inc     %rax
        jmp     .Lvec_tail

.Lvec_done:
        # horizontal sum of the two q lanes
        movapd  %xmm9, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm9
        movsd   %xmm9, (%r8,%r12,8)     # q[i] = result

        inc     %r12
        jmp     .Lrow

.Ldone:
        pop     %r13
        pop     %r12
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
