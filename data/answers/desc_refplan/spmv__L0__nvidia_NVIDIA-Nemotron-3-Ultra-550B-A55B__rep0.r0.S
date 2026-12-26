/* spmv.s - Sparse Matrix-Vector Multiply (CSR) */
/* System V AMD64 ABI, GNU Assembler, AT&T syntax */

.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Arguments on entry (System V AMD64):
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     *   [rsp+8] = y   (7th argument on stack)
     *
     * Register assignment:
     *   rdi : remaining row count (decremented)
     *   rdx : pointer to rowptr[i] (advances by 8 each row)
     *   r10 : pointer to y[i]      (advances by 8 each row)
     *   rax : k (current nonzero index)
     *   rsi : end index (rowptr[i+1])
     *   r11 : col[k] (column index)
     *   xmm0: row sum (double)
     *   xmm1: temporary product (double)
     */
    movq    8(%rsp), %r10          # load y pointer

.Louter:
    testq   %rdi, %rdi
    jz      .Lend                  # if nrows == 0, return (nrows>=1 per spec, but safe)

    movq    (%rdx), %rax           # k = rowptr[i]
    movq    8(%rdx), %rsi          # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0.0

.Linner:
    cmpq    %rsi, %rax
    jge     .Lstore                # if k >= end, row done

    movq    (%rcx, %rax, 8), %r11  # r11 = col[k]
    vmovsd  (%r8, %rax, 8), %xmm1  # xmm1 = val[k]
    vmulsd  (%r9, %r11, 8), %xmm1, %xmm1  # xmm1 *= x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += xmm1

    incq    %rax                   # k++
    jmp     .Linner

.Lstore:
    vmovsd  %xmm0, (%r10)          # y[i] = sum

    addq    $8, %rdx               # rowptr++
    addq    $8, %r10               # y++
    decq    %rdi                   # nrows--
    jnz     .Louter

.Lend:
    ret

.size spmv, .-spmv
