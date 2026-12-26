# syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k], for j <= i
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
# Uses SSE2 only. Callee-saved registers rbx, r12, r13, r14 are preserved.

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        movapd  %xmm0, %xmm14          # xmm14 = alpha
        movapd  %xmm1, %xmm15          # xmm15 = beta

        mov     %rdi, %rbx             # rbx = n
        mov     %rsi, %r11             # r11 = m*8 (bytes per row of A)
        shl     $3, %r11
        mov     %rbx, %r14             # r14 = n*8 (bytes per row of C)
        shl     $3, %r14

        mov     %rdx, %rsi             # rsi = C base
        mov     %rcx, %rdi             # rdi = A base

        test    %rbx, %rbx
        jle     .Lret

        mov     %rsi, %r12             # r12 = pointer to row i of C
        mov     %rdi, %r13             # r13 = pointer to row i of A
        xor     %rax, %rax             # rax = i

.Louter:
        xor     %r9, %r9               # r9 = j
        mov     %rdi, %r8              # r8 = pointer to row j of A

.Linner:
        cmp     %rax, %r9              # if j > i, row finished
        ja      .Lnexti

        # ---- dot product of row i and row j of A ----
        xorpd   %xmm2, %xmm2           # packed accumulator
        xor     %r10, %r10             # r10 = byte offset k*8
        mov     %r11, %rdx
        sub     $16, %rdx              # rdx = rowbytes - 16
        jl      .Lscalar               # fewer than 2 elements: scalar only

.Lpacked:
        cmp     %rdx, %r10
        ja      .Lpackdone
        movupd  (%r13, %r10), %xmm3
        movupd  (%r8, %r10), %xmm4
        mulpd   %xmm4, %xmm3
        addpd   %xmm3, %xmm2
        add     $16, %r10
        jmp     .Lpacked

.Lpackdone:
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3          # low lane of xmm3 = high lane
        addsd   %xmm3, %xmm2           # xmm2 low = sum of both lanes

.Lscalar:
        cmp     %r11, %r10
        jae     .Ldone
        movsd   (%r13, %r10), %xmm3
        mulsd   (%r8, %r10), %xmm3
        addsd   %xmm3, %xmm2
        add     $8, %r10
        jmp     .Lscalar

.Ldone:
        # ---- C[i][j] = alpha*sum + beta*C[i][j] ----
        mulsd   %xmm14, %xmm2
        lea     (%r12, %r9, 8), %rdx   # address of C[i][j]
        movsd   (%rdx), %xmm3
        mulsd   %xmm15, %xmm3
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%rdx)

        add     %r11, %r8              # next row of A (j+1)
        inc     %r9
        jmp     .Linner

.Lnexti:
        add     %r14, %r12             # next row of C
        add     %r11, %r13             # next row of A
        inc     %rax
        cmp     %rbx, %rax
        jl      .Louter

.Lret:
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
