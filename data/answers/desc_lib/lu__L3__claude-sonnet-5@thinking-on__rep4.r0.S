/* x86-64 AT&T syntax, SysV ABI
 * long lu(long n, double *A, long *ipiv)
 *
 * rdi = n, rsi = A, rdx = ipiv
 * returns k+1 for first column with zero pivot, else 0
 */

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF

        .text
        .globl lu
        .type lu,@function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12      # n
        movq    %rsi, %r13      # A
        movq    %rdx, %r14      # ipiv
        xorq    %r15, %r15      # result = 0
        xorq    %rbx, %rbx      # k = 0
        xorq    %r9,  %r9       # rowk_off = k*n = 0

.Louter:
        cmpq    %r12, %rbx
        jge     .Lend_outer

        /* pivot search: p = k, maxval = fabs(A[k][k]) */
        movq    %rbx, %rax              # p = k
        movq    %r9, %rcx
        addq    %rbx, %rcx              # idx = rowk_off + k
        movsd   (%r13,%rcx,8), %xmm0
        andpd   .Labsmask(%rip), %xmm0  # maxval = fabs(...)

        movq    %rbx, %rcx
        incq    %rcx                    # i = k+1
        movq    %r9, %r8
        addq    %r12, %r8               # row_i_off = rowk_off + n

.Lpivot_loop:
        cmpq    %r12, %rcx
        jge     .Lpivot_done
        movq    %r8, %rdx
        addq    %rbx, %rdx              # idx = row_i_off + k
        movsd   (%r13,%rdx,8), %xmm1
        andpd   .Labsmask(%rip), %xmm1
        ucomisd %xmm0, %xmm1
        jbe     .Lpivot_no_update
        movsd   %xmm1, %xmm0
        movq    %rcx, %rax              # p = i
.Lpivot_no_update:
        incq    %rcx
        addq    %r12, %r8
        jmp     .Lpivot_loop

.Lpivot_done:
        movq    %rax, (%r14,%rbx,8)     # ipiv[k] = p

        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jne     .Lnonzero
        /* maxval == 0 */
        testq   %r15, %r15
        jnz     .Lskip_col
        leaq    1(%rbx), %r15
        jmp     .Lskip_col

.Lnonzero:
        cmpq    %rbx, %rax
        je      .Lno_swap
        movq    %rax, %r10
        imulq   %r12, %r10              # row_p_off = p*n
        xorq    %rcx, %rcx              # j = 0
.Lswap_loop:
        cmpq    %r12, %rcx
        jge     .Lno_swap
        movq    %r9, %rdx
        addq    %rcx, %rdx
        movsd   (%r13,%rdx,8), %xmm3
        movq    %r10, %r11
        addq    %rcx, %r11
        movsd   (%r13,%r11,8), %xmm4
        movsd   %xmm4, (%r13,%rdx,8)
        movsd   %xmm3, (%r13,%r11,8)
        incq    %rcx
        jmp     .Lswap_loop

.Lno_swap:
        movq    %r9, %rdx
        addq    %rbx, %rdx
        movsd   (%r13,%rdx,8), %xmm5    # diag

        movq    %rbx, %rcx
        incq    %rcx                    # i = k+1
        movq    %r9, %r8
        addq    %r12, %r8               # row_i_off = rowk_off + n

.Lelim_loop:
        cmpq    %r12, %rcx
        jge     .Lelim_done
        movq    %r8, %rdx
        addq    %rbx, %rdx              # idx = row_i_off + k
        movsd   (%r13,%rdx,8), %xmm6
        divsd   %xmm5, %xmm6            # factor = A[i][k] / diag
        movsd   %xmm6, (%r13,%rdx,8)

        movq    %rbx, %r11
        incq    %r11                    # j = k+1
.Lrow_update:
        cmpq    %r12, %r11
        jge     .Lrow_update_done
        movq    %r8, %rdx
        addq    %r11, %rdx              # idx_i = row_i_off + j
        movq    %r9, %rax
        addq    %r11, %rax              # idx_k = rowk_off + j
        movsd   (%r13,%rax,8), %xmm8
        mulsd   %xmm6, %xmm8
        movsd   (%r13,%rdx,8), %xmm7
        subsd   %xmm8, %xmm7
        movsd   %xmm7, (%r13,%rdx,8)
        incq    %r11
        jmp     .Lrow_update
.Lrow_update_done:
        incq    %rcx
        addq    %r12, %r8
        jmp     .Lelim_loop

.Lelim_done:
.Lskip_col:
        incq    %rbx
        addq    %r12, %r9
        jmp     .Louter

.Lend_outer:
        movq    %r15, %rax
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size lu, .-lu
