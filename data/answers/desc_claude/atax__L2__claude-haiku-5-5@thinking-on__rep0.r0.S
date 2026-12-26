# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Step 1: tmp[i] = sum_j A[i*n+j] * x[j]
# Step 2: y[j]   = sum_i A[i*n+j] * tmp[i]   (computed as y = sum_i tmp[i] * row_i)

        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Keep arguments in callee-saved registers
        movq    %rdi, %r12              # r12 = m
        movq    %rsi, %r13              # r13 = n
        movq    %rdx, %r14              # r14 = A
        movq    %rcx, %r15              # r15 = x
        movq    %r9,  %rbp              # rbp = tmp
                                        # r8  = y (unchanged)

        movq    %r13, %rdi
        shlq    $3, %rdi                # rdi = row stride in bytes = n*8

        movq    %r13, %r11
        andq    $-4, %r11               # r11 = n rounded down to multiple of 4

        # ---------------- Step 1: tmp = A * x ----------------
        xorl    %r10d, %r10d            # i = 0
        movq    %r14, %rbx              # rbx = current row pointer

.Lrow:
        cmpq    %r12, %r10
        jae     .Lrow_done

        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        xorl    %eax, %eax              # j = 0

.Ldot4:
        cmpq    %r11, %rax
        jae     .Ldot_reduce
        vmovupd (%rbx,%rax,8), %ymm1
        vmulpd  (%r15,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Ldot4

.Ldot_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # 2 partial sums
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = total

.Ldot1:
        cmpq    %r13, %rax
        jae     .Ldot_store
        vmovsd  (%rbx,%rax,8), %xmm1
        vmulsd  (%r15,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ldot1

.Ldot_store:
        vmovsd  %xmm0, (%rbp,%r10,8)    # tmp[i] = sum
        addq    %rdi, %rbx              # next row
        incq    %r10
        jmp     .Lrow

.Lrow_done:

        # ---------------- Step 2: y = zero ----------------
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax

.Lzero4:
        cmpq    %r11, %rax
        jae     .Lzero1
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4

.Lzero1:
        cmpq    %r13, %rax
        jae     .Lzero_done
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        jmp     .Lzero1

.Lzero_done:

        # ---------------- Step 2: y += tmp[i] * A_row_i ----------------
        xorl    %r10d, %r10d            # i = 0
        movq    %r14, %rbx              # row pointer = A

.Lcol_row:
        cmpq    %r12, %r10
        jae     .Lall_done

        vbroadcastsd (%rbp,%r10,8), %ymm2   # t = tmp[i] in all lanes
        xorl    %eax, %eax              # j = 0

.Lacc4:
        cmpq    %r11, %rax
        jae     .Lacc1
        vmulpd  (%rbx,%rax,8), %ymm2, %ymm1
        vaddpd  (%r8,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lacc4

.Lacc1:
        cmpq    %r13, %rax
        jae     .Lacc_next
        vmovsd  (%rbx,%rax,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r8,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        jmp     .Lacc1

.Lacc_next:
        addq    %rdi, %rbx
        incq    %r10
        jmp     .Lcol_row

.Lall_done:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
