# gesummv: y = alpha*A*x + beta*B*x, with tmp = A*x
#
# Arguments (System V AMD64):
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Scalar SSE2 code. Each dot product is accumulated in the same j-order as
# the C reference, and no FMA is used, so rounding matches it exactly.

        .text
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r10              # r10 = n
        test    %r10, %r10
        jle     .Ldone                  # n <= 0: nothing to do

        mov     %rsi, %r12              # r12 = pointer to current row of A
        mov     %rdx, %r13              # r13 = pointer to current row of B
        mov     %r10, %r15
        shl     $3, %r15                # r15 = row stride in bytes = n*8

        xor     %rax, %rax              # rax = i
.Louter:
        cmp     %r10, %rax
        jge     .Ldone

        xorpd   %xmm2, %xmm2            # xmm2 = tmp[i] accumulator
        xorpd   %xmm3, %xmm3            # xmm3 = y[i] accumulator
        xor     %r14, %r14              # r14 = j

.Linner:
        cmp     %r10, %r14
        jge     .Linner_done

        movsd   (%r8,%r14,8), %xmm4     # xmm4 = x[j]

        movsd   (%r12,%r14,8), %xmm5    # A[i][j]
        mulsd   %xmm4, %xmm5
        addsd   %xmm5, %xmm2            # tmp += A[i][j]*x[j]

        movsd   (%r13,%r14,8), %xmm6    # B[i][j]
        mulsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm3            # y += B[i][j]*x[j]

        inc     %r14
        jmp     .Linner

.Linner_done:
        movsd   %xmm2, (%rcx,%rax,8)    # tmp[i] = tmp accumulator

        mulsd   %xmm0, %xmm2           # xmm2 = alpha * tmp[i]
        mulsd   %xmm1, %xmm3           # xmm3 = beta  * y[i]
        addsd   %xmm3, %xmm2           # xmm2 = alpha*tmp[i] + beta*y[i]
        movsd   %xmm2, (%r9,%rax,8)    # y[i] = result

        add     %r15, %r12              # advance A to next row
        add     %r15, %r13              # advance B to next row
        inc     %rax
        jmp     .Louter

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
