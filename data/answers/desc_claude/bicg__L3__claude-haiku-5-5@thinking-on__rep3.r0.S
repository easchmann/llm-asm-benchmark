# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV AMD64 arguments on entry:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
#   7th argument r at 8(%rsp)
#
# Uses SSE2 only (2-wide packed doubles, unaligned loads/stores).
# One pass over A computes both results:
#   s[j] += r[i] * A[i][j]      (s zeroed first)
#   q[i]  = sum_j A[i][j] * p[j]

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        mov     8(%rsp), %r10           # r11 pointer: r (7th argument)

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12
        and     $-2, %r12               # r12 = m rounded down to even (vector part)
        mov     %rdi, %r15
        shl     $3, %r15                # r15 = row stride in bytes = m*8

        # ---- zero s[0..m-1] ----
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
zero_vec:
        cmp     %r12, %rax
        jge     zero_tail
        movupd  %xmm0, (%rcx,%rax,8)
        add     $2, %rax
        jmp     zero_vec
zero_tail:
        cmp     %rdi, %rax
        jge     zero_done
        movsd   %xmm0, (%rcx,%rax,8)
zero_done:

        # ---- main loop over rows ----
        xor     %r13, %r13              # i = 0
row_loop:
        cmp     %rsi, %r13
        jge     all_done

        movsd   (%r10,%r13,8), %xmm1    # ri = r[i]
        unpcklpd %xmm1, %xmm1           # broadcast ri to both lanes
        xorpd   %xmm2, %xmm2            # vector accumulator for q[i]
        xor     %eax, %eax              # j = 0

inner_vec:
        cmp     %r12, %rax
        jge     inner_vec_done

        movupd  (%rdx,%rax,8), %xmm3    # a = A[i][j..j+1]
        movupd  (%r9,%rax,8), %xmm4     # p[j..j+1]
        movapd  %xmm3, %xmm5
        mulpd   %xmm4, %xmm5            # a * p
        addpd   %xmm5, %xmm2            # acc += a * p

        movupd  (%rcx,%rax,8), %xmm6    # s[j..j+1]
        mulpd   %xmm1, %xmm3            # a * ri
        addpd   %xmm3, %xmm6
        movupd  %xmm6, (%rcx,%rax,8)    # s[j..j+1] += ri * a

        add     $2, %rax
        jmp     inner_vec

inner_vec_done:
        # horizontal sum of xmm2 into low lane
        movapd  %xmm2, %xmm0
        unpckhpd %xmm0, %xmm0           # xmm0 = [hi, hi]
        addsd   %xmm0, %xmm2            # low lane = lo + hi

        # scalar tail (only when m is odd)
        cmp     %rdi, %rax
        jge     tail_done
        movsd   (%rdx,%rax,8), %xmm3    # a
        movapd  %xmm3, %xmm5
        mulsd   (%r9,%rax,8), %xmm5     # a * p[j]
        addsd   %xmm5, %xmm2
        mulsd   %xmm1, %xmm3            # a * ri
        addsd   (%rcx,%rax,8), %xmm3    # s[j] += ri * a
        movsd   %xmm3, (%rcx,%rax,8)
tail_done:

        movsd   %xmm2, (%r8,%r13,8)     # q[i] = acc

        add     %r15, %rdx              # advance A to next row
        inc     %r13
        jmp     row_loop

all_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
