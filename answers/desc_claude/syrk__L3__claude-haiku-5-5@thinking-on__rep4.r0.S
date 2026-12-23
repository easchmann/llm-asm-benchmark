/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * For each i in [0,n) and j in [0,i] (lower triangle incl. diagonal):
 *     C[i*n+j] = alpha * dot(A[i,:], A[j,:]) + beta * C[i*n+j]
 * Entries above the diagonal are not touched.
 *
 * SysV args: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 * Uses SSE2 only (packed doubles, 2 lanes), no calls.
 */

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
        mov     %rdx, %r10              # r10 = C base
        mov     %rcx, %r11              # r11 = A base

        xor     %rbx, %rbx              # rbx = i
.Li:
        cmp     %r8, %rbx
        jge     .Ldone

        # r13 = &A[i][0]
        mov     %rbx, %rax
        imul    %r9, %rax
        lea     (%r11,%rax,8), %r13

        # r15 = &C[i][0]
        mov     %rbx, %rax
        imul    %r8, %rax
        lea     (%r10,%rax,8), %r15

        xor     %r12, %r12              # r12 = j
.Lj:
        cmp     %rbx, %r12              # if j > i, row finished
        jg      .Lnexti

        # r14 = &A[j][0]
        mov     %r12, %rax
        imul    %r9, %rax
        lea     (%r11,%rax,8), %r14

        xorpd   %xmm2, %xmm2            # accumulator (2 lanes)

        # rdx = m rounded down to even (vector bound)
        mov     %r9, %rdx
        and     $-2, %rdx

        xor     %rbp, %rbp              # rbp = k
.Lkv:
        cmp     %rdx, %rbp
        jge     .Lkt
        movupd  (%r13,%rbp,8), %xmm3
        movupd  (%r14,%rbp,8), %xmm4
        mulpd   %xmm4, %xmm3
        addpd   %xmm3, %xmm2
        add     $2, %rbp
        jmp     .Lkv

.Lkt:                                   # scalar tail (at most one element)
        cmp     %r9, %rbp
        jge     .Lkr
        movsd   (%r13,%rbp,8), %xmm3
        mulsd   (%r14,%rbp,8), %xmm3
        addsd   %xmm3, %xmm2
        add     $1, %rbp
        jmp     .Lkt

.Lkr:                                   # horizontal sum of xmm2 into low lane
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3
        addsd   %xmm3, %xmm2

        # C[i][j] = alpha*dot + beta*C[i][j]
        mulsd   %xmm0, %xmm2
        lea     (%r15,%r12,8), %rax
        movsd   (%rax), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rax)

        inc     %r12
        jmp     .Lj

.Lnexti:
        inc     %rbx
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
