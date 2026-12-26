.globl spmv
.type spmv, @function
.align 16
spmv:
    /* Arguments:
     *   rdi = nrows
     *   rsi = ncols (unused)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   stack: y at 8(%rsp) on entry
     */

    /* Save y pointer (caller-saved r10) before pushing callee-saved regs */
    mov     8(%rsp), %r10          # r10 = y

    /* Save callee-saved registers we will use */
    push    %r12
    push    %r13
    .cfi_offset %r12, -16
    .cfi_offset %r13, -24

    xor     %r11, %r11             # r11 = row index i = 0

.L_outer_loop:
    cmp     %rdi, %r11
    jge     .L_outer_end

    /* Load rowptr[i] and rowptr[i+1] */
    mov     (%rdx, %r11, 8), %rax          # rax = rowptr[i] (start index k)
    mov     8(%rdx, %r11, 8), %r12         # r12 = rowptr[i+1] (end index)

    /* Zero two accumulators to break dependency chain */
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    cmp     %r12, %rax
    jge     .L_inner_end

.L_inner_loop:
    /* First element */
    mov     (%rcx, %rax, 8), %r13          # r13 = col[k]
    movsd   (%r8, %rax, 8), %xmm0          # xmm0 = val[k]
    movsd   (%r9, %r13, 8), %xmm1          # xmm1 = x[col[k]]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    inc     %rax
    cmp     %r12, %rax
    jge     .L_inner_end

    /* Second element */
    mov     (%rcx, %rax, 8), %r13
    movsd   (%r8, %rax, 8), %xmm0
    movsd   (%r9, %r13, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    inc     %rax
    cmp     %r12, %rax
    jl      .L_inner_loop

.L_inner_end:
    /* Combine accumulators and store result */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r10, %r11, 8)         # y[i] = sum

    inc     %r11
    jmp     .L_outer_loop

.L_outer_end:
    pop     %r13
    pop     %r12
    ret

.size spmv, .-spmv
