.section .text
.globl spmv
.type spmv, @function
.cfi_startproc
spmv:
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    movq    %rsp, %rbp
    .cfi_def_cfa_register %rbp
    pushq   %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24

    /* Arguments:
     *   rdi = nrows
     *   rsi = ncols (unused)
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rbp+16] = y (7th argument on stack)
     */

    movq    16(%rbp), %r10        # y pointer
    movq    %rdx, %r11            # r11 = current rowptr pointer (rowptr[i])

.outer_loop:
    movq    (%r11), %rbx          # rbx = rowptr[i] (start index k)
    movq    8(%r11), %rsi         # rsi = rowptr[i+1] (end index k)
    addq    $8, %r11              # advance rowptr pointer for next iteration

    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

    cmpq    %rbx, %rsi
    jbe     .store_result         # if start >= end (empty row), skip inner loop

.inner_loop:
    movq    (%rcx, %rbx, 8), %rax     # rax = col[k]
    vmovsd  (%r8, %rbx, 8), %xmm1     # xmm1 = val[k]
    vmovsd  (%r9, %rax, 8), %xmm2     # xmm2 = x[col[k]]
    vmulsd  %xmm1, %xmm2, %xmm2       # xmm2 = val[k] * x[col[k]]
    vaddsd  %xmm2, %xmm0, %xmm0       # accumulator += xmm2
    incq    %rbx
    cmpq    %rbx, %rsi
    jne     .inner_loop

.store_result:
    vmovsd  %xmm0, (%r10)       # y[i] = accumulator
    addq    $8, %r10            # advance y pointer
    decq    %rdi                # nrows--
    jnz     .outer_loop

    popq    %rbx
    .cfi_def_cfa_offset 16
    popq    %rbp
    .cfi_def_cfa_register %rsp
    ret
.cfi_endproc
.size spmv, .-spmv
