# mm2: D = beta*D + (alpha*A*B)*C
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# Phase 2: D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# Register use: xmm0 = alpha, xmm1 = beta (preserved throughout).
# Stack frame holds the integer arguments; B, C, D come from the stack.

        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $72, %rsp

        # Frame layout:
        #   0: ni   8: nj   16: nk   24: nl
        #  32: tmp 40: A    48: B    56: C   64: D
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)
        mov     128(%rsp), %rax     # B
        mov     %rax, 48(%rsp)
        mov     136(%rsp), %rax     # C
        mov     %rax, 56(%rsp)
        mov     144(%rsp), %rax     # D
        mov     %rax, 64(%rsp)

        # ---------------- Phase 1: tmp = alpha * A * B ----------------
        xor     %r12, %r12              # i = 0
.L1_i:
        cmp     0(%rsp), %r12
        jge     .L2_start
        xor     %r13, %r13              # j = 0
.L1_j:
        cmp     8(%rsp), %r13
        jge     .L1_i_next

        pxor    %xmm2, %xmm2            # acc = 0

        # r10 = &A[i][0]
        mov     %r12, %rax
        imul    16(%rsp), %rax          # i*nk
        mov     40(%rsp), %r10
        lea     (%r10,%rax,8), %r10

        # r11 = &B[0][j]
        mov     48(%rsp), %r11
        lea     (%r11,%r13,8), %r11

        # rbx = byte stride between rows of B (nj*8)
        mov     8(%rsp), %rbx
        shl     $3, %rbx

        xor     %r14, %r14              # k = 0
.L1_k:
        cmp     16(%rsp), %r14
        jge     .L1_k_done
        movsd   (%r10), %xmm3
        mulsd   (%r11), %xmm3
        addsd   %xmm3, %xmm2
        add     $8, %r10
        add     %rbx, %r11
        inc     %r14
        jmp     .L1_k
.L1_k_done:
        mulsd   %xmm0, %xmm2            # acc *= alpha

        # tmp[i*nj + j] = acc
        mov     %r12, %rax
        imul    8(%rsp), %rax
        add     %r13, %rax
        mov     32(%rsp), %r10
        movsd   %xmm2, (%r10,%rax,8)

        inc     %r13
        jmp     .L1_j
.L1_i_next:
        inc     %r12
        jmp     .L1_i

        # ---------------- Phase 2: D = beta*D + tmp * C ----------------
.L2_start:
        xor     %r12, %r12              # i = 0
.L2_i:
        cmp     0(%rsp), %r12
        jge     .Ldone
        xor     %r13, %r13              # l = 0
.L2_l:
        cmp     24(%rsp), %r13
        jge     .L2_i_next

        # rax = i*nl + l (index into D)
        mov     %r12, %rax
        imul    24(%rsp), %rax
        add     %r13, %rax

        # acc = beta * D[rax]
        mov     64(%rsp), %r10
        movsd   (%r10,%rax,8), %xmm2
        mulsd   %xmm1, %xmm2

        # r10 = &tmp[i][0]
        mov     %r12, %r11
        imul    8(%rsp), %r11           # i*nj
        mov     32(%rsp), %r10
        lea     (%r10,%r11,8), %r10

        # r11 = &C[0][l]
        mov     56(%rsp), %r11
        lea     (%r11,%r13,8), %r11

        # rbx = byte stride between rows of C (nl*8)
        mov     24(%rsp), %rbx
        shl     $3, %rbx

        xor     %r14, %r14              # j = 0
.L2_j:
        cmp     8(%rsp), %r14
        jge     .L2_store
        movsd   (%r10), %xmm3
        mulsd   (%r11), %xmm3
        addsd   %xmm3, %xmm2
        add     $8, %r10
        add     %rbx, %r11
        inc     %r14
        jmp     .L2_j

.L2_store:
        mov     64(%rsp), %r10
        movsd   %xmm2, (%r10,%rax,8)

        inc     %r13
        jmp     .L2_l
.L2_i_next:
        inc     %r12
        jmp     .L2_i

.Ldone:
        add     $72, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
