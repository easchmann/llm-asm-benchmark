# x86-64 System V implementation of atax:
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp)
#
# Register use:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#   r10 = row index i, r11 = row pointer (A + i*n), r12 = row stride in bytes (n*8)
#   rax = column index j, r13 = j+2 scratch
#
# Step 1: tmp[i] = sum_j A[i][j] * x[j]
# Step 2: y[j] = sum_i A[i][j] * tmp[i]   (computed row by row as axpy updates)

        .text
        .globl  atax
        .type   atax, @function

atax:
        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        pushq   %r12
        pushq   %r13

        movq    %rsi, %r12
        shlq    $3, %r12                # r12 = n * 8 (row stride in bytes)

        # ---------- Step 1: tmp = A * x ----------
        xorl    %r10d, %r10d            # i = 0
        movq    %rdx, %r11              # row pointer = A
.Lrow1:
        cmpq    %rdi, %r10
        jge     .Lstep2

        xorpd   %xmm0, %xmm0            # packed accumulator (2 lanes)
        xorl    %eax, %eax              # j = 0
.Ldot2:
        leaq    2(%rax), %r13
        cmpq    %rsi, %r13
        jg      .Ldot1
        movupd  (%r11,%rax,8), %xmm1
        movupd  (%rcx,%rax,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        movq    %r13, %rax
        jmp     .Ldot2
.Ldot1:
        cmpq    %rsi, %rax
        jge     .Ldotdone
        movsd   (%r11,%rax,8), %xmm1
        mulsd   (%rcx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
.Ldotdone:
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # bring high lane down
        addsd   %xmm1, %xmm0            # xmm0[0] = sum of both lanes
        movsd   %xmm0, (%r9,%r10,8)     # tmp[i] = result

        addq    %r12, %r11              # next row
        incq    %r10
        jmp     .Lrow1

        # ---------- Step 2: y = A^T * tmp ----------
.Lstep2:
        xorl    %eax, %eax
.Lzero:
        cmpq    %rsi, %rax
        jge     .Lzdone
        movq    $0, (%r8,%rax,8)        # y[j] = 0.0 (bit pattern of +0.0)
        incq    %rax
        jmp     .Lzero
.Lzdone:
        xorl    %r10d, %r10d            # i = 0
        movq    %rdx, %r11              # row pointer = A
.Lrow2:
        cmpq    %rdi, %r10
        jge     .Lret

        movsd   (%r9,%r10,8), %xmm3     # t = tmp[i]
        unpcklpd %xmm3, %xmm3           # broadcast t to both lanes

        xorl    %eax, %eax              # j = 0
.Laxpy2:
        leaq    2(%rax), %r13
        cmpq    %rsi, %r13
        jg      .Laxpy1
        movupd  (%r11,%rax,8), %xmm1    # A[i][j..j+1]
        mulpd   %xmm3, %xmm1
        movupd  (%r8,%rax,8), %xmm2     # y[j..j+1]
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%r8,%rax,8)
        movq    %r13, %rax
        jmp     .Laxpy2
.Laxpy1:
        cmpq    %rsi, %rax
        jge     .Lrow2next
        movsd   (%r11,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   (%r8,%rax,8), %xmm1
        movsd   %xmm1, (%r8,%rax,8)
.Lrow2next:
        addq    %r12, %r11
        incq    %r10
        jmp     .Lrow2

.Lret:
        popq    %r13
        popq    %r12
.Ldone:
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
