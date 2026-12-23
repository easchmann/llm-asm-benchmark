# syrk.S - C := alpha * A * A^T + beta * C, lower triangle (j <= i) only
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
# Uses SSE2 only (packed double). No calls, no AVX-512.

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %rbx
        push    %r12
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone
        test    %rsi, %rsi
        jle     .Ldone

        movapd  %xmm0, %xmm14           # xmm14 = alpha
        movapd  %xmm1, %xmm15           # xmm15 = beta

        xor     %r8d, %r8d              # i = 0
.Li:
        cmp     %rdi, %r8               # i < n ?
        jge     .Ldone
        mov     %r8, %rax
        imul    %rsi, %rax              # i * m
        lea     (%rcx,%rax,8), %r10     # r10 = &A[i][0]
        mov     %r8, %rax
        imul    %rdi, %rax              # i * n
        lea     (%rdx,%rax,8), %r12     # r12 = &C[i][0]

        xor     %r9d, %r9d              # j = 0
.Lj:
        cmp     %r8, %r9                # j <= i ?
        jg      .Lnexti
        mov     %r9, %rax
        imul    %rsi, %rax              # j * m
        lea     (%rcx,%rax,8), %r11     # r11 = &A[j][0]

        # dot = sum_k A[i][k] * A[j][k], k = 0..m-1
        xorpd   %xmm2, %xmm2            # accumulator 0 (2 lanes)
        xorpd   %xmm3, %xmm3            # accumulator 1 (2 lanes)
        mov     %rsi, %r15
        and     $-4, %r15               # r15 = m rounded down to multiple of 4
        xor     %ebx, %ebx              # k = 0
.Lk4:
        cmp     %r15, %rbx
        jae     .Ltail
        movupd  (%r10,%rbx,8), %xmm4
        movupd  (%r11,%rbx,8), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2
        movupd  16(%r10,%rbx,8), %xmm6
        movupd  16(%r11,%rbx,8), %xmm7
        mulpd   %xmm7, %xmm6
        addpd   %xmm6, %xmm3
        add     $4, %rbx
        jmp     .Lk4

.Ltail:
        cmp     %rsi, %rbx              # k < m ?
        jae     .Lreduce
        movsd   (%r10,%rbx,8), %xmm4
        mulsd   (%r11,%rbx,8), %xmm4
        addsd   %xmm4, %xmm2
        inc     %rbx
        jmp     .Ltail

.Lreduce:
        addpd   %xmm3, %xmm2            # merge accumulators
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3           # xmm3.lo = high lane of xmm2
        addsd   %xmm3, %xmm2            # xmm2.lo = dot

        mulsd   %xmm14, %xmm2           # xmm2 = alpha * dot

        lea     (%r12,%r9,8), %rax      # &C[i][j]
        movsd   (%rax), %xmm4
        mulsd   %xmm15, %xmm4           # beta * C[i][j]
        addsd   %xmm2, %xmm4
        movsd   %xmm4, (%rax)

        inc     %r9
        jmp     .Lj

.Lnexti:
        inc     %r8
        jmp     .Li

.Ldone:
        pop     %r15
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
