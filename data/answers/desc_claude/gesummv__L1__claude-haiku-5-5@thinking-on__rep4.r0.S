/* gesummv.S - y = alpha*A*x + beta*B*x, with tmp = A*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * SysV AMD64 register mapping on entry:
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Inner dot products are vectorised 4-wide with AVX (ymm), followed by
 * a scalar tail. Uses only AVX/SSE2 instructions, no AVX-512, no calls.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r14              # r14 = n
        movq    %rdi, %rbx
        shlq    $3, %rbx                # rbx = row stride in bytes (n*8)
        movq    %rdi, %r15
        andq    $-4, %r15               # r15 = n rounded down to multiple of 4

        xorq    %r10, %r10              # r10 = i
        movq    %rsi, %r12              # r12 = &A[i][0]
        movq    %rdx, %r13              # r13 = &B[i][0]

.Lrow:
        cmpq    %r14, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     # acc for A*x
        vxorpd  %ymm3, %ymm3, %ymm3     # acc for B*x
        xorq    %r11, %r11              # r11 = j

.Lvec:
        cmpq    %r15, %r11
        jge     .Lvec_done
        vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
        vmovupd (%r12,%r11,8), %ymm5    # A[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%r13,%r11,8), %ymm6    # B[i][j..j+3]
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec

.Lvec_done:
        # horizontal reduction of ymm2 -> xmm2[0]
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2
        # horizontal reduction of ymm3 -> xmm3[0]
        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm7, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

.Ltail:
        cmpq    %r14, %r11
        jge     .Ltail_done
        vmovsd  (%r8,%r11,8), %xmm4     # x[j]
        vmovsd  (%r12,%r11,8), %xmm5    # A[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%r13,%r11,8), %xmm6    # B[i][j]
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3
        incq    %r11
        jmp     .Ltail

.Ltail_done:
        # tmp[i] = sum_j A[i][j]*x[j]
        vmovsd  %xmm2, (%rcx,%r10,8)
        # y[i] = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * tmp[i]
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * (B*x)[i]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)

        addq    %rbx, %r12
        addq    %rbx, %r13
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
