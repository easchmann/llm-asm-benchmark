/*
 * long lu(long n, double *A, long *ipiv)
 *
 * In-place LU factorization with partial (row) pivoting.
 *   A    : n x n matrix, row-major: element (i,j) is A[i*n + j]
 *   ipiv : n longs, receives the pivot row index for each column k
 *   returns info (1-based index of the first exactly-zero pivot column, else 0)
 *
 * GNU assembler (AT&T syntax), System V AMD64 ABI, Linux.
 * Uses AVX/AVX2 (VEX-encoded scalar + 128/256-bit SIMD). No external calls.
 *
 * rbx = n
 * rbp = info
 * r12 = A
 * r13 = ipiv
 * r14 = k (current column)
 * r10 = row stride in bytes (8*n)
 */

        .text
        .globl  lu
        .type   lu, @function
        .p2align 4
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              # n
        movq    %rsi, %r12              # A
        movq    %rdx, %r13              # ipiv
        movq    %rbx, %r10
        shlq    $3, %r10                # r10 = 8*n (row bytes)
        xorl    %ebp, %ebp              # info = 0
        xorl    %r14d, %r14d            # k = 0
        vmovapd absmask(%rip), %xmm4    # |x| mask

.Lcol_loop:                             # ---- for k = 0 .. n-1 ----
        cmpq    %rbx, %r14
        jge     .Ldone

        movq    %r14, %r9
        imulq   %r10, %r9               # r9 = k * rowbytes
        movq    %r14, %r8
        shlq    $3, %r8                 # r8 = 8*k

        # ---- pivot search: largest |A[i][k]|, i = k .. n-1,
        #      smallest index kept on ties (strict '>' update) ----
        leaq    (%r12,%r9), %rdi
        addq    %r8, %rdi               # rdi = &A[k][k]
        vmovsd  (%rdi), %xmm0
        vandpd  %xmm4, %xmm0, %xmm0     # best = |A[k][k]|
        movq    %r14, %rsi              # p = k
        movq    %r14, %rax              # i = k
.Lpfind:
        incq    %rax
        cmpq    %rbx, %rax
        jge     .Lpfind_done
        addq    %r10, %rdi
        vmovsd  (%rdi), %xmm1
        vandpd  %xmm4, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           # |A[i][k]| vs best
        jbe     .Lpfind                 # not strictly greater -> skip
        vmovapd %xmm1, %xmm0
        movq    %rax, %rsi              # p = i
        jmp     .Lpfind
.Lpfind_done:

        movq    %rsi, (%r13,%r14,8)     # ipiv[k] = p

        # ---- test A[p][k] != 0 ----
        movq    %rsi, %rax
        imulq   %r10, %rax              # rax = p * rowbytes
        movq    %r12, %rdx
        addq    %rax, %rdx
        addq    %r8, %rdx               # rdx = &A[p][k]
        vmovsd  (%rdx), %xmm1
        vpxor   %xmm2, %xmm2, %xmm2
        vucomisd %xmm1, %xmm2           # compare 0 with A[p][k]
        jne     .Lswap_div              # nonzero -> swap + scale

        # zero pivot column: record info only for the first occurrence
        testq   %rbp, %rbp
        jne     .Lupdate
        leaq    1(%r14), %rbp           # info = k+1
        jmp     .Lupdate

.Lswap_div:
        # ---- swap rows k and p (all n columns) ----
        cmpq    %r14, %rsi
        je      .Lno_swap
        movq    %r12, %rdi
        addq    %r9, %rdi               # rdi = row k
        movq    %r12, %r11
        addq    %rax, %r11              # r11 = row p
        movq    %rbx, %rax
        andq    $-4, %rax               # 4-double vector limit
        xorl    %ecx, %ecx
.Lswap_vec:
        cmpq    %rax, %rcx
        jge     .Lswap_tail
        vmovups (%rdi,%rcx,8), %ymm0
        vmovups (%r11,%rcx,8), %ymm1
        vmovups %ymm1, (%rdi,%rcx,8)
        vmovups %ymm0, (%r11,%rcx,8)
        addq    $4, %rcx
        jmp     .Lswap_vec
.Lswap_tail:
        cmpq    %rbx, %rcx
        jge     .Lno_swap
        vmovsd  (%rdi,%rcx,8), %xmm0
        vmovsd  (%r11,%rcx,8), %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        vmovsd  %xmm0, (%r11,%rcx,8)
        incq    %rcx
        jmp     .Lswap_tail
.Lno_swap:

        # ---- scale multipliers: A[i][k] /= A[k][k], i = k+1 .. n-1 ----
        movq    %r12, %rdx
        addq    %r9, %rdx
        addq    %r8, %rdx               # rdx = &A[k][k]
        vmovsd  (%rdx), %xmm1           # divisor (pivot value, nonzero)
        addq    %r10, %rdx              # rdx = &A[k+1][k]
        movq    %r14, %rcx
.Ldiv_loop:
        incq    %rcx
        cmpq    %rbx, %rcx
        jge     .Lupdate
        vmovsd  (%rdx), %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        addq    %r10, %rdx
        jmp     .Ldiv_loop

.Lupdate:
        # ---- elimination: for i = k+1 .. n-1,
        #        for j = k+1 .. n-1: A[i][j] -= A[i][k] * A[k][j] ----
        movq    %r12, %rdi
        addq    %r9, %rdi               # rdi = row k base
        movq    %r14, %rcx              # i = k
.Lrow_loop:
        incq    %rcx
        cmpq    %rbx, %rcx
        jge     .Lcol_next

        movq    %rcx, %rax
        imulq   %r10, %rax
        leaq    (%r12,%rax), %r11       # row i
        movq    %r14, %rax
        shlq    $3, %rax                # 8*k
        addq    %rax, %r11              # r11 = &A[i][k]
        vmovsd  (%r11), %xmm3           # multiplier A[i][k]
        vbroadcastsd %xmm3, %ymm3
        leaq    8(%r11), %r8            # r8  = &A[i][k+1]
        leaq    (%rdi,%rax), %rsi
        addq    $8, %rsi                # rsi = &A[k][k+1]

        movq    %r14, %rdx
        incq    %rdx                    # j = k+1
.Lelim_vec:
        movq    %rbx, %rax
        subq    $3, %rax
        cmpq    %rax, %rdx
        jge     .Lelim_tail             # need j+3 <= n-1 for a 4-wide op
        vmovupd (%r8), %ymm0            # A[i][j..j+3]
        vmovupd (%rsi), %ymm1           # A[k][j..j+3]
        vmulpd  %ymm3, %ymm1, %ymm1     # mult * A[k][j..j+3]
        vsubpd  %ymm1, %ymm0, %ymm0     # A[i][j..j+3] - (mult * A[k][j..j+3])
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %rsi
        addq    $4, %rdx
        jmp     .Lelim_vec
.Lelim_tail:
        cmpq    %rbx, %rdx
        jge     .Lelim_done             # up to 3 elements left
        vmovsd  (%r8), %xmm0            # A[i][j]
        vmovsd  (%rsi), %xmm1           # A[k][j]
        vmulsd  %xmm3, %xmm1, %xmm1     # mult * A[k][j]
        vsubsd  %xmm1, %xmm0, %xmm0     # A[i][j] - (mult * A[k][j])
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %rsi
        incq    %rdx
        jmp     .Lelim_tail
.Lelim_done:
        jmp     .Lrow_loop

.Lcol_next:
        incq    %r14
        jmp     .Lcol_loop

.Ldone:
        vzeroupper
        movq    %rbp, %rax
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .rodata
        .align 16
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
