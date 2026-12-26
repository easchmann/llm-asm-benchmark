# bicg: s = A^T r, q = A p for row-major n x m matrix A
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# SysV: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg r at 8(%rsp) on entry

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        push    %rbx
        push    %r13
        push    %r14
        # 7th argument (r) is at 8(%rsp) on entry; 3 pushes shift it to 32(%rsp)
        mov     32(%rsp), %r10          # r

        # s[0..m-1] = 0.0
        xorpd   %xmm0, %xmm0
        xor     %rax, %rax
.Lzero:
        cmp     %rdi, %rax
        jge     .Lzero_done
        movsd   %xmm0, (%rcx,%rax,8)
        inc     %rax
        jmp     .Lzero
.Lzero_done:

        lea     (,%rdi,8), %r14         # row stride in bytes = m*8
        mov     %rdi, %r13
        and     $-2, %r13               # r13 = m rounded down to even
        xor     %r11, %r11              # i = 0

.Li:
        cmp     %rsi, %r11
        jge     .Ldone

        movsd   (%r10,%r11,8), %xmm4    # ri = r[i]
        unpcklpd %xmm4, %xmm4           # xmm4 = (ri, ri)
        xorpd   %xmm5, %xmm5            # acc = 0.0 (q[i] accumulator)
        xor     %rbx, %rbx              # j = 0

        # main loop: two columns per iteration
.Ljp:
        cmp     %r13, %rbx
        jge     .Ljt
        movupd  (%rdx,%rbx,8), %xmm0    # xmm0 = (A[j], A[j+1])
        movapd  %xmm0, %xmm1
        mulpd   %xmm4, %xmm1            # (ri*A[j], ri*A[j+1])
        movupd  (%rcx,%rbx,8), %xmm2    # s[j], s[j+1]
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rcx,%rbx,8)    # store s updates

        # q[i] += A[j]*p[j]; q[i] += A[j+1]*p[j+1]  (sequential order)
        movsd   (%r9,%rbx,8), %xmm3
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm5
        movsd   8(%r9,%rbx,8), %xmm3
        unpckhpd %xmm0, %xmm0           # low lane = A[j+1]
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm5

        add     $2, %rbx
        jmp     .Ljp

        # tail: odd m leaves one column
.Ljt:
        cmp     %rdi, %rbx
        jge     .Lrow_end
        movsd   (%rdx,%rbx,8), %xmm0    # A[j]
        movapd  %xmm0, %xmm1
        mulsd   %xmm4, %xmm1            # ri*A[j]
        movsd   (%rcx,%rbx,8), %xmm2    # s[j]
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rcx,%rbx,8)

        movsd   (%r9,%rbx,8), %xmm3     # p[j]
        mulsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm5

        inc     %rbx
        jmp     .Ljt

.Lrow_end:
        movsd   %xmm5, (%r8,%r11,8)     # q[i] = acc
        add     %r14, %rdx              # A += m (next row)
        inc     %r11
        jmp     .Li

.Ldone:
        pop     %r14
        pop     %r13
        pop     %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
