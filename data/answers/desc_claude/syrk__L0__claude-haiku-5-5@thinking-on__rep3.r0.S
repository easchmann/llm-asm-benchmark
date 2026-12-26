# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
#
# Only the lower triangle (j <= i) of C is updated. Each element receives
# the same sequence of IEEE operations as the reference C code, so results
# match exactly. Only SSE2 instructions are used. No calls are made.

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               # r8  = n
        mov     %rsi, %r9               # r9  = m
        mov     %rcx, %r11              # r11 = A base
        mov     %rcx, %rbp              # rbp = pointer to row i of A
        mov     %rdx, %rbx              # rbx = pointer to row i of C

        mov     %r8, %r13
        shl     $3, %r13                # r13 = n*8  (C row stride in bytes)
        mov     %r9, %r15
        shl     $3, %r15                # r15 = m*8  (A row stride in bytes)

        movapd  %xmm1, %xmm2
        unpcklpd %xmm2, %xmm2           # xmm2 = {beta, beta}

        xor     %r14, %r14              # r14 = i = 0

.Li:
        cmp     %r8, %r14
        jge     .Ldone

        lea     1(%r14), %r12           # r12 = len = i+1  (j runs over 0..i)

        # ---- C[i,j] *= beta for j in [0, len) ----
        xor     %rax, %rax              # rax = j
.Lscale2:
        lea     2(%rax), %rdx
        cmp     %r12, %rdx
        jg      .Lscale1
        movupd  (%rbx,%rax,8), %xmm3
        mulpd   %xmm2, %xmm3
        movupd  %xmm3, (%rbx,%rax,8)
        add     $2, %rax
        jmp     .Lscale2
.Lscale1:
        cmp     %r12, %rax
        jge     .Lscale_done
        movsd   (%rbx,%rax,8), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, (%rbx,%rax,8)
.Lscale_done:

        # ---- for k in [0, m): C[i,j] += (alpha*A[i,k]) * A[j,k] ----
        xor     %rdi, %rdi              # rdi = k = 0
.Lk:
        cmp     %r9, %rdi
        jge     .Lk_done

        # xmm4 = {t, t} where t = alpha * A[i,k]
        movsd   (%rbp,%rdi,8), %xmm4
        mulsd   %xmm0, %xmm4
        unpcklpd %xmm4, %xmm4

        lea     (%r11,%rdi,8), %r10     # r10 = &A[j,k], starting at j = 0
        xor     %rax, %rax              # rax = j
.Lj2:
        lea     2(%rax), %rdx
        cmp     %r12, %rdx
        jg      .Lj1
        movsd   (%r10), %xmm5           # A[j,k]
        movsd   (%r10,%r15), %xmm6      # A[j+1,k]
        unpcklpd %xmm6, %xmm5           # xmm5 = {A[j,k], A[j+1,k]}
        mulpd   %xmm4, %xmm5            # t * A[j,k]
        movupd  (%rbx,%rax,8), %xmm7
        addpd   %xmm5, %xmm7
        movupd  %xmm7, (%rbx,%rax,8)
        lea     (%r10,%r15,2), %r10
        add     $2, %rax
        jmp     .Lj2
.Lj1:
        cmp     %r12, %rax
        jge     .Lj_done
        movsd   (%r10), %xmm5
        mulsd   %xmm4, %xmm5
        movsd   (%rbx,%rax,8), %xmm7
        addsd   %xmm5, %xmm7
        movsd   %xmm7, (%rbx,%rax,8)
.Lj_done:
        inc     %rdi
        jmp     .Lk
.Lk_done:

        # advance to row i+1
        add     %r13, %rbx              # C row pointer += n*8
        add     %r15, %rbp              # A row pointer += m*8
        inc     %r14
        jmp     .Li

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
