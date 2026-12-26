# =============================================================================
# syrk.S
#
#   void syrk(long n, long m, double alpha, double beta, double *C,
#             const double *A);
#
#   C := beta*C + alpha * A * A^T   for the lower triangle of C (j <= i),
#   entries above the diagonal are left untouched.
#
#   C is n x n, A is n x m, both row-major.
#   C[i][j] = alpha * sum_k A[i][k]*A[j][k] + beta * C[i][j]
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Register file on entry:
#   n    -> rdi        m   -> rsi        alpha -> xmm0
#   beta -> xmm1       C   -> rdx        A     -> rcx
#
# Register map inside:
#   rbx : i (outer row index)            r8  : j (inner index)
#   r10 : &A[i][0]  (row i of A)         r11 : &A[j][0]
#   rbp : &C[i][0]  (start of row i of C)
#   rdx : &C[i][j]  (element written)
#   r9  : 8*n (C row stride)
#   rax : k (dot-product index)
#   r12 : m & ~15  (4-vector block limit)
#   r13 : m & ~1   (paired tail limit)
#   xmm0 : alpha   xmm1 : beta
#   ymm2..ymm5 : main dot accumulators    xmm6 : tail accumulator
#   ymm6/ymm7, xmm8/xmm9 : product temporaries
# =============================================================================

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %rbx                    # save callee-saved registers
        push    %rbp
        push    %r12
        push    %r13

        mov     %rcx, %r10              # r10 = A  (row i pointer)
        mov     %rdx, %rbp              # rbp = C  (row i pointer)
        lea     (,%rdi,8), %r9          # r9  = 8*n (C row stride in bytes)
        mov     %rsi, %r12
        andq    $-16, %r12              # r12 = m rounded down to multiple of 16
        mov     %rsi, %r13
        andq    $-2,  %r13              # r13 = m rounded down to multiple of 2
        xor     %ebx, %ebx              # i = 0

.Liloop:                                # ---- for i = 0 .. n-1 ----
        mov     %rbp, %rdx              # rdx = &C[i][0]
        mov     %rcx, %r11              # reset row-j pointer to A[0][0]
        xor     %r8d, %r8d              # j = 0

.Ljloop:                                # ---- for j = 0 .. i ----
        # dot = A[i,:] . A[j,:]
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        xor     %eax,  %eax             # k = 0

        cmp     %r12, %rax              # m < 16 ? skip block loop
        jae     .Ltail2

.Lkmain:                                # ---- main loop: 16 doubles/iter ----
        vmovupd (%r10,%rax,8), %ymm6
        vmovupd (%r11,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 32(%r10,%rax,8), %ymm6
        vmovupd 32(%r11,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        vmovupd 64(%r10,%rax,8), %ymm6
        vmovupd 64(%r11,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4

        vmovupd 96(%r10,%rax,8), %ymm6
        vmovupd 96(%r11,%rax,8), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        addq    $16, %rax
        cmp     %r12, %rax
        jb      .Lkmain

.Ltail2:                                # ---- tail loop: 2 doubles/iter ----
        vxorpd  %ymm6, %ymm6, %ymm6     # zero whole ymm6 (also upper half)
.Ltailloop:
        cmp     %r13, %rax
        jae     .Lreduce
        vmovupd (%r10,%rax,8), %xmm8
        vmovupd (%r11,%rax,8), %xmm9
        vmulpd  %xmm9, %xmm8, %xmm8
        vaddpd  %xmm8, %xmm6, %xmm6
        addq    $2, %rax
        jmp     .Ltailloop

.Lreduce:                               # ---- horizontal sum of accumulators ----
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm2, %ymm2     # fold in tail accumulator
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[63:0] = full dot product

        testb   $1, %sil                # m odd ? handle the last element
        je      .Lnoscalar
        mov     %rsi, %rax
        dec     %rax                    # k = m-1
        vmovsd  (%r10,%rax,8), %xmm7
        vmovsd  (%r11,%rax,8), %xmm8
        vmulsd  %xmm8, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm2, %xmm2
.Lnoscalar:

        # ---- C[i][j] = alpha*dot + beta*C[i][j] ----
        vmulsd  %xmm0, %xmm2, %xmm2     # dot *= alpha
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)           # store 8 bytes only (one double)
        addq    $8, %rdx                # next element of row i of C

        # next j
        addq    $1, %r8
        lea     (%r11,%rsi,8), %r11     # advance row-j pointer by m doubles
        cmp     %rbx, %r8               # j <= i ?
        jbe     .Ljloop

        # next i
        lea     (%r10,%rsi,8), %r10     # advance row-i pointer of A by m doubles
        addq    %r9, %rbp               # advance C row pointer by one full row
        addq    %r9, %rdx               # skip remaining entries of row i in C
        addq    $1, %rbx
        cmp     %rdi, %rbx              # i < n ?
        jb      .Liloop                 # (rdx reset from rbp at loop top)

        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
