        .text
        .globl  lu
        .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#   returns info in rax
#
# Register use:
#   r12 = n            rbx = A          r13 = ipiv
#   r14 = info         r15 = k          rbp = p
#   r11 = k*n          rax = k*n + k    xmm15 = |.| mask
#   xmm14 = 0.0

lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # n
        movq    %rsi, %rbx              # A
        movq    %rdx, %r13              # ipiv
        xorq    %r14, %r14              # info = 0
        xorq    %r15, %r15              # k = 0

        pcmpeqd %xmm15, %xmm15
        psrlq   $1, %xmm15              # 0x7fff... in each lane (abs mask)
        xorpd   %xmm14, %xmm14          # 0.0

.Lk_loop:
        cmpq    %r12, %r15
        jge     .Ldone

        movq    %r15, %r11
        imulq   %r12, %r11              # r11 = k*n
        leaq    (%r11,%r15), %rax       # rax = k*n + k

        # p = k, best = |A[k][k]|
        movq    %r15, %rbp
        movsd   (%rbx,%rax,8), %xmm1
        andpd   %xmm15, %xmm1

        # search i = k+1 .. n-1
        leaq    1(%r15), %rcx
        leaq    (%rax,%r12), %rsi       # idx = i*n + k, i = k+1
.Lpiv_loop:
        cmpq    %r12, %rcx
        jge     .Lpiv_done
        movsd   (%rbx,%rsi,8), %xmm0
        andpd   %xmm15, %xmm0
        ucomisd %xmm1, %xmm0            # flags for xmm0 vs xmm1
        jbe     .Lpiv_next              # not (|a_i| > best), NaN included
        movapd  %xmm0, %xmm1
        movq    %rcx, %rbp
.Lpiv_next:
        addq    %r12, %rsi
        incq    %rcx
        jmp     .Lpiv_loop
.Lpiv_done:

        movq    %rbp, (%r13,%r15,8)     # ipiv[k] = p

        # rdx = p*n + k, load raw pivot value
        movq    %rbp, %rdx
        imulq   %r12, %rdx
        addq    %r15, %rdx
        movsd   (%rbx,%rdx,8), %xmm2
        ucomisd %xmm14, %xmm2
        jp      .Lnonzero               # unordered: value != 0
        je      .Lzero                  # equal to 0
.Lnonzero:
        cmpq    %r15, %rbp
        je      .Lnoswap

        # swap rows k and p
        movq    %rbp, %rdi
        imulq   %r12, %rdi              # p*n
        movq    %r11, %rsi              # k*n
        xorq    %r8, %r8
.Lswap_loop:
        cmpq    %r12, %r8
        jge     .Lnoswap
        movsd   (%rbx,%rsi,8), %xmm0
        movsd   (%rbx,%rdi,8), %xmm1
        movsd   %xmm1, (%rbx,%rsi,8)
        movsd   %xmm0, (%rbx,%rdi,8)
        incq    %rsi
        incq    %rdi
        incq    %r8
        jmp     .Lswap_loop
.Lnoswap:
        movsd   (%rbx,%rax,8), %xmm3    # pivot A[k][k]

        # scale: A[i][k] /= pivot for i = k+1 .. n-1
        leaq    1(%r15), %rcx
        leaq    (%rax,%r12), %rsi
.Lscale_loop:
        cmpq    %r12, %rcx
        jge     .Lscale_done
        movsd   (%rbx,%rsi,8), %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, (%rbx,%rsi,8)
        addq    %r12, %rsi
        incq    %rcx
        jmp     .Lscale_loop
.Lscale_done:
        jmp     .Lupdate

.Lzero:
        testq   %r14, %r14
        jnz     .Lupdate
        leaq    1(%r15), %r14           # info = k+1

.Lupdate:
        # rank-1 update of trailing matrix:
        # A[i][j] -= A[i][k] * A[k][j], i,j in k+1..n-1
        leaq    1(%r15), %r9            # i = k+1
        leaq    (%r11,%r12), %r10       # r10 = i*n = (k+1)*n
.Lupd_i:
        cmpq    %r12, %r9
        jge     .Lupd_done

        leaq    (%r10,%r15), %rdi       # i*n + k
        movsd   (%rbx,%rdi,8), %xmm5
        unpcklpd %xmm5, %xmm5           # broadcast l = A[i][k]

        leaq    1(%r15), %r8            # j = k+1
.Lupd_pack:
        leaq    2(%r8), %rdi
        cmpq    %r12, %rdi
        jg      .Lupd_tail
        leaq    (%r11,%r8), %rdi        # k*n + j
        movupd  (%rbx,%rdi,8), %xmm6
        mulpd   %xmm5, %xmm6            # l * A[k][j]
        leaq    (%r10,%r8), %rdi        # i*n + j
        movupd  (%rbx,%rdi,8), %xmm7
        subpd   %xmm6, %xmm7
        movupd  %xmm7, (%rbx,%rdi,8)
        addq    $2, %r8
        jmp     .Lupd_pack

.Lupd_tail:
        cmpq    %r12, %r8
        jge     .Lupd_i_next
        leaq    (%r11,%r8), %rdi
        movsd   (%rbx,%rdi,8), %xmm6
        mulsd   %xmm5, %xmm6
        leaq    (%r10,%r8), %rdi
        movsd   (%rbx,%rdi,8), %xmm7
        subsd   %xmm6, %xmm7
        movsd   %xmm7, (%rbx,%rdi,8)
        incq    %r8
        jmp     .Lupd_tail

.Lupd_i_next:
        addq    %r12, %r10
        incq    %r9
        jmp     .Lupd_i
.Lupd_done:

        incq    %r15                    # k++
        jmp     .Lk_loop

.Ldone:
        movq    %r14, %rax
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
