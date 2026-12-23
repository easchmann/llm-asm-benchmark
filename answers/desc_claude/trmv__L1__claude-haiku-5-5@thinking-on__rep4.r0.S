# trmv: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
#
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Uses SSE2 only (packed double, unaligned loads). Each row's dot product
# runs over j = 0..i (count = i+1), using two packed accumulators for
# 4 doubles per iteration, then a 2-wide and scalar tail.

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        test    %rdi, %rdi
        jle     .Ldone

        push    %rbx
        push    %r12

        xor     %r8, %r8                # r8  = i (row index)
        mov     %rdi, %r9
        shl     $3, %r9                 # r9  = row stride in bytes (n*8)
        mov     %rsi, %r10              # r10 = pointer to row i of L

.Lrow:
        lea     1(%r8), %r11            # r11 = count = i+1 (elements in row)
        xorpd   %xmm0, %xmm0            # accumulator A
        xorpd   %xmm1, %xmm1            # accumulator B
        mov     %r10, %rax              # rax = L row pointer (walks j)
        mov     %rdx, %r12              # r12 = x pointer (walks j)
        mov     %r11, %rbx              # rbx = remaining count

        cmp     $4, %rbx
        jb      .Ltail2

.Lblk4:
        movupd  (%rax), %xmm2
        movupd  16(%rax), %xmm3
        movupd  (%r12), %xmm4
        movupd  16(%r12), %xmm5
        mulpd   %xmm4, %xmm2
        mulpd   %xmm5, %xmm3
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1
        add     $32, %rax
        add     $32, %r12
        sub     $4, %rbx
        cmp     $4, %rbx
        jae     .Lblk4

.Ltail2:
        cmp     $2, %rbx
        jb      .Ltail1
        movupd  (%rax), %xmm2
        movupd  (%r12), %xmm4
        mulpd   %xmm4, %xmm2
        addpd   %xmm2, %xmm0
        add     $16, %rax
        add     $16, %r12
        sub     $2, %rbx

.Ltail1:
        test    %rbx, %rbx
        jz      .Lreduce
        movsd   (%rax), %xmm2
        mulsd   (%r12), %xmm2
        addsd   %xmm2, %xmm0

.Lreduce:
        addpd   %xmm1, %xmm0            # combine accumulators: [s0, s1]
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # xmm1.low = s1
        addsd   %xmm1, %xmm0            # xmm0.low = s0 + s1
        movsd   %xmm0, (%rcx)
        add     $8, %rcx

        add     %r9, %r10               # next row of L
        inc     %r8
        cmp     %rdi, %r8
        jb      .Lrow

        pop     %r12
        pop     %rbx
.Ldone:
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
