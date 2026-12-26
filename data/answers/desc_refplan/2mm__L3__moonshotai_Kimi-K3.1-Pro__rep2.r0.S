        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Stack arguments after the six pushes. */
        movq    56(%rsp), %r10          /* B */
        movq    64(%rsp), %r11          /* C */
        movq    72(%rsp), %r12          /* D */

        /*
         * Phase 1: tmp[i][j] = sum_k alpha*A[i][k]*B[k][j].
         * r13 = current tmp row, r14 = current A row.
         */
        movq    %r9, %r14
        movq    %r8, %r13
        movq    %rsi, %r9
        andq    $-4, %r9                /* nj rounded down to a multiple of 4 */
        xorl    %ebx, %ebx              /* i = 0 */

.Lmm2_p1_row:
        /* Clear the current tmp row. */
        xorl    %eax, %eax
        vxorpd  %ymm4, %ymm4, %ymm4

.Lmm2_p1_zero_vector:
        cmpq    %r9, %rax
        jge     .Lmm2_p1_zero_tail
        vmovups %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lmm2_p1_zero_vector

.Lmm2_p1_zero_tail:
        cmpq    %rsi, %rax
        jge     .Lmm2_p1_zero_done
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lmm2_p1_zero_tail

.Lmm2_p1_zero_done:
        xorl    %ebp, %ebp              /* k = 0 */
        movq    %r10, %r15              /* B row k */

.Lmm2_p1_k:
        cmpq    %rdx, %rbp
        jge     .Lmm2_p1_row_done

        vmulsd  (%r14,%rbp,8), %xmm0, %xmm2
        vbroadcastsd %xmm2, %ymm2       /* alpha * A[i][k] */
        xorl    %eax, %eax              /* j = 0 */

.Lmm2_p1_j_vector:
        cmpq    %r9, %rax
        jge     .Lmm2_p1_j_tail
        vmovups (%r15,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovups %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lmm2_p1_j_vector

.Lmm2_p1_j_tail:
        cmpq    %rsi, %rax
        jge     .Lmm2_p1_j_done
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lmm2_p1_j_tail

.Lmm2_p1_j_done:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15     /* next B row */
        jmp     .Lmm2_p1_k

.Lmm2_p1_row_done:
        incq    %rbx
        leaq    (%r14,%rdx,8), %r14     /* next A row */
        leaq    (%r13,%rsi,8), %r13     /* next tmp row */
        cmpq    %rdi, %rbx
        jl      .Lmm2_p1_row

        /*
         * Phase 2: D[i][l] = beta*D[i][l]
         *                    + sum_j tmp[i][j]*C[j][l].
         * r13 = current tmp row, r14 = current D row.
         */
        movq    %r8, %r13
        movq    %r12, %r14
        movq    %rcx, %r9
        andq    $-4, %r9                /* nl rounded down to a multiple of 4 */
        vbroadcastsd %xmm1, %ymm3       /* beta */
        xorl    %ebx, %ebx              /* i = 0 */

.Lmm2_p2_row:
        /* Scale the current D row by beta. */
        xorl    %eax, %eax

.Lmm2_p2_scale_vector:
        cmpq    %r9, %rax
        jge     .Lmm2_p2_scale_tail
        vmovups (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovups %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lmm2_p2_scale_vector

.Lmm2_p2_scale_tail:
        cmpq    %rcx, %rax
        jge     .Lmm2_p2_scale_done
        vmulsd  (%r14,%rax,8), %xmm1, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lmm2_p2_scale_tail

.Lmm2_p2_scale_done:
        xorl    %ebp, %ebp              /* j = 0 */
        movq    %r11, %r15              /* C row j */

.Lmm2_p2_j:
        cmpq    %rsi, %rbp
        jge     .Lmm2_p2_row_done

        vbroadcastsd (%r13,%rbp,8), %ymm2
        xorl    %eax, %eax              /* l = 0 */

.Lmm2_p2_l_vector:
        cmpq    %r9, %rax
        jge     .Lmm2_p2_l_tail
        vmovups (%r15,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  (%r14,%rax,8), %ymm4, %ymm4
        vmovups %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lmm2_p2_l_vector

.Lmm2_p2_l_tail:
        cmpq    %rcx, %rax
        jge     .Lmm2_p2_l_done
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r14,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lmm2_p2_l_tail

.Lmm2_p2_l_done:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     /* next C row */
        jmp     .Lmm2_p2_j

.Lmm2_p2_row_done:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     /* next tmp row */
        leaq    (%r14,%rcx,8), %r14     /* next D row */
        cmpq    %rdi, %rbx
        jl      .Lmm2_p2_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
