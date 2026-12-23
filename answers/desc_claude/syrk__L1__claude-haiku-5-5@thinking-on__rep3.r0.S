# syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k], for j <= i
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (System V AMD64):
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use:
#   rbx = n, r12 = m, r13 = C base, r14 = A base, r15 = i
#   r10 = j, r11 = k, r9 = m*8 (row stride of A in bytes)
#   rsi = &A[i][0], rdi = &A[j][0], r8 = &C[i][0]
#   xmm2 = packed dot accumulator, xmm3..xmm5 = temporaries

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              # n
        mov     %rsi, %r12              # m
        mov     %rdx, %r13              # C
        mov     %rcx, %r14              # A

        mov     %r12, %r9
        shl     $3, %r9                 # r9 = m*8 (bytes per row of A)

        xor     %r15, %r15              # i = 0

.Louter:
        cmp     %rbx, %r15              # if i >= n, done
        jge     .Ldone

        # rsi = &A[i][0] = A + i*m*8
        mov     %r15, %rax
        imul    %r12, %rax
        lea     (%r14,%rax,8), %rsi

        # r8 = &C[i][0] = C + i*n*8
        mov     %r15, %rax
        imul    %rbx, %rax
        lea     (%r13,%rax,8), %r8

        xor     %r10, %r10              # j = 0
        mov     %r14, %rdi              # rdi = &A[j][0], starts at A

.Linner:
        cmp     %r15, %r10              # if j > i, next row
        jg      .Lnext_i

        # ---- dot product of A[i] and A[j] over k in [0, m) ----
        xorpd   %xmm2, %xmm2
        xor     %r11, %r11              # k = 0

.Lvec:
        lea     2(%r11), %rax
        cmp     %r12, %rax              # if k+2 > m, go to scalar tail
        jg      .Ltail
        movupd  (%rsi,%r11,8), %xmm3
        movupd  (%rdi,%r11,8), %xmm4
        mulpd   %xmm4, %xmm3
        addpd   %xmm3, %xmm2
        mov     %rax, %r11
        jmp     .Lvec

.Ltail:
        cmp     %r12, %r11              # if k >= m, reduce
        jge     .Lreduce
        movsd   (%rsi,%r11,8), %xmm3
        mulsd   (%rdi,%r11,8), %xmm3
        addsd   %xmm3, %xmm2

.Lreduce:
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3           # xmm3.low = high lane of xmm2
        addsd   %xmm3, %xmm2            # xmm2.low = dot product

        # ---- C[i][j] = beta*C[i][j] + alpha*dot ----
        mulsd   %xmm0, %xmm2            # alpha * dot
        movsd   (%r8,%r10,8), %xmm5     # C[i][j]
        mulsd   %xmm1, %xmm5            # beta * C[i][j]
        addsd   %xmm2, %xmm5
        movsd   %xmm5, (%r8,%r10,8)

        add     %r9, %rdi               # rdi = &A[j+1][0]
        inc     %r10
        jmp     .Linner

.Lnext_i:
        inc     %r15
        jmp     .Louter

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
