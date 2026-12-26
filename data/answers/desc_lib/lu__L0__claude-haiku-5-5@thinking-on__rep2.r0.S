# LU factorization with partial pivoting (column-wise pivot search, row swap,
# division-based scaling, rank-1 trailing update), matching the reference C.
# long lu(long n, double *A, long *ipiv)   rdi=n, rsi=A, rdx=ipiv

        .text
        .globl  lu
        .type   lu, @function
lu:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12                  # r12 = n
        mov     %rsi, %r13                  # r13 = A
        mov     %rdx, %r14                  # r14 = ipiv
        xor     %r15d, %r15d                # r15 = info
        mov     %r12, %r11
        shl     $3, %r11                    # r11 = row stride in bytes (n*8)
        mov     $0x7fffffffffffffff, %rax
        movq    %rax, %xmm14                # xmm14 = abs mask
        pxor    %xmm15, %xmm15              # xmm15 = 0.0

        xor     %ebx, %ebx                  # rbx = k
.Lk_loop:
        cmp     %r12, %rbx
        jge     .Ldone

        mov     %rbx, %rbp                  # p = k
        mov     %rbx, %r10
        shl     $3, %r10                    # r10 = k*8 (column byte offset)

        # xmm0 = |A[k][k]|
        mov     %rbx, %rax
        imul    %r11, %rax
        add     %r10, %rax
        movsd   (%r13,%rax), %xmm0
        andpd   %xmm14, %xmm0

        lea     1(%rbx), %rcx               # i = k+1
.Lsearch:
        cmp     %r12, %rcx
        jge     .Lsearch_done
        mov     %rcx, %rax
        imul    %r11, %rax
        add     %r10, %rax
        movsd   (%r13,%rax), %xmm1
        andpd   %xmm14, %xmm1
        comisd  %xmm0, %xmm1                # NaN-safe: take branch only if xmm1 > xmm0
        jbe     .Lsearch_next
        movapd  %xmm1, %xmm0
        mov     %rcx, %rbp                  # p = i
.Lsearch_next:
        inc     %rcx
        jmp     .Lsearch
.Lsearch_done:
        mov     %rbp, (%r14,%rbx,8)         # ipiv[k] = p

        # xmm0 = A[p][k]
        mov     %rbp, %rax
        imul    %r11, %rax
        add     %r10, %rax
        movsd   (%r13,%rax), %xmm0
        ucomisd %xmm15, %xmm0               # zero test: equal and ordered => zero
        jp      .Lnonzero
        je      .Lzero

.Lnonzero:
        cmp     %rbx, %rbp
        je      .Lnoswap
        # swap entire rows k and p
        mov     %rbx, %rax
        imul    %r11, %rax
        add     %r13, %rax                  # rax = &A[k][0]
        mov     %rbp, %rdx
        imul    %r11, %rdx
        add     %r13, %rdx                  # rdx = &A[p][0]
        xor     %ecx, %ecx
.Lswap:
        movsd   (%rax,%rcx), %xmm1
        movsd   (%rdx,%rcx), %xmm2
        movsd   %xmm2, (%rax,%rcx)
        movsd   %xmm1, (%rdx,%rcx)
        add     $8, %rcx
        cmp     %r11, %rcx
        jb      .Lswap
.Lnoswap:
        # r9 = &A[k][k], xmm2 = pivot
        mov     %rbx, %r9
        imul    %r11, %r9
        add     %r10, %r9
        add     %r13, %r9
        movsd   (%r9), %xmm2

        # A[i][k] /= pivot for i > k
        lea     (%r9,%r11), %r8             # r8 = &A[k+1][k]
        lea     1(%rbx), %rcx
.Lscale:
        cmp     %r12, %rcx
        jge     .Lscale_done
        movsd   (%r8), %xmm0
        divsd   %xmm2, %xmm0
        movsd   %xmm0, (%r8)
        add     %r11, %r8
        inc     %rcx
        jmp     .Lscale
.Lscale_done:
        jmp     .Lupdate

.Lzero:
        test    %r15, %r15
        jnz     .Lupdate
        lea     1(%rbx), %r15               # info = k+1 (first occurrence)

.Lupdate:
        # r9 = &A[k][k]
        mov     %rbx, %r9
        imul    %r11, %r9
        add     %r10, %r9
        add     %r13, %r9
        # rsi = (n-k)*8 : exclusive byte limit for column offsets
        mov     %r12, %rsi
        sub     %rbx, %rsi
        shl     $3, %rsi
        # r8 = &A[k+1][k]
        lea     (%r9,%r11), %r8
        lea     1(%rbx), %rcx               # i = k+1
.Lui:
        cmp     %r12, %rcx
        jge     .Lk_next
        movsd   (%r8), %xmm3                # A[i][k]
        mov     $8, %rdi                    # byte offset for j = k+1
.Luj:
        cmp     %rsi, %rdi
        jge     .Luj_done
        movsd   (%r9,%rdi), %xmm4          # A[k][j]
        mulsd   %xmm3, %xmm4                # A[i][k]*A[k][j]
        movsd   (%r8,%rdi), %xmm5          # A[i][j]
        subsd   %xmm4, %xmm5
        movsd   %xmm5, (%r8,%rdi)
        add     $8, %rdi
        jmp     .Luj
.Luj_done:
        add     %r11, %r8
        inc     %rcx
        jmp     .Lui

.Lk_next:
        inc     %rbx
        jmp     .Lk_loop

.Ldone:
        mov     %r15, %rax
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
