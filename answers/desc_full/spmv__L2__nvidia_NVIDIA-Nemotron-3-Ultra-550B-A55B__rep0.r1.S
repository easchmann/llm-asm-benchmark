/* 
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format
 * y = M * x
 * 
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * GNU Assembler, AT&T syntax, x86-64 Linux, System V ABI
 * Uses AVX instructions (vmovsd, vmulsd, vaddsd)
 */

.section .text
.globl spmv
.type spmv, @function
.align 16

spmv:
.cfi_startproc
    /* Prologue: Save callee-saved registers and set up frame pointer */
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    movq    %rsp, %rbp
    .cfi_def_cfa_register %rbp

    pushq   %rbx
    .cfi_offset %rbx, -24
    pushq   %r12
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_offset %r13, -40

    /* 
     * Argument registers (System V AMD64 ABI):
     * RDI = nrows
     * RSI = ncols (unused)
     * RDX = rowptr
     * RCX = col
     * R8  = val
     * R9  = x
     * Stack (16(%rbp)) = y
     */

    /* Register assignment:
     * R11 = outer loop counter (rows remaining)
     * RDX = rowptr pointer (advances each row)
     * RBX = inner loop index j (current nonzero index)
     * R12 = inner loop end index (rowptr[i+1])
     * R13 = y pointer (advances each row)
     * RAX = temporary for column index
     * XMM0 = accumulator (sum)
     * XMM1 = val[j] * x[col[j]] (product)
     * XMM2 = x[col[j]]
     */

    movq    %rdi, %r11            /* R11 = nrows */
    movq    16(%rbp), %r13        /* R13 = y (from stack) */

    testq   %r11, %r11
    jz      .Ldone                /* nrows >= 1 guaranteed, but safe */

.Louter_loop:
    /* Initialize accumulator for this row */
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0.0 */

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rbx          /* RBX = rowptr[i] (start index) */
    movq    8(%rdx), %r12         /* R12 = rowptr[i+1] (end index) */
    addq    $8, %rdx              /* Advance rowptr for next iteration */

    /* Check for empty row */
    cmpq    %rbx, %r12
    je      .Lstore_result        /* If start == end, sum remains 0 */

    /* Inner loop: process 2 nonzeros per iteration */
    .p2align 4
.Linner_loop:
    /* First nonzero */
    cmpq    %rbx, %r12
    jge     .Linner_end
    vmovsd  (%r8,%rbx,8), %xmm1           /* val[j] */
    movq    (%rcx,%rbx,8), %rax           /* col[j] */
    vmovsd  (%r9,%rax,8), %xmm2           /* x[col[j]] */
    vmulsd  %xmm1, %xmm2, %xmm1           /* product = val * x */
    vaddsd  %xmm1, %xmm0, %xmm0           /* sum += product */
    incq    %rbx

    /* Second nonzero */
    cmpq    %rbx, %r12
    jge     .Linner_end
    vmovsd  (%r8,%rbx,8), %xmm1
    movq    (%rcx,%rbx,8), %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx

    jmp     .Linner_loop

.Linner_end:
    /* Handle remaining odd element if loop count was odd */
    cmpq    %rbx, %r12
    jge     .Lstore_result
    vmovsd  (%r8,%rbx,8), %xmm1
    movq    (%rcx,%rbx,8), %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore_result:
    /* Store y[i] = sum */
    vmovsd  %xmm0, (%r13)
    addq    $8, %r13              /* Advance y pointer */

    /* Next row */
    decq    %r11
    jnz     .Louter_loop

.Ldone:
    /* Epilogue: Restore registers and return */
    popq    %r13
    .cfi_restore %r13
    popq    %r12
    .cfi_restore %r12
    popq    %rbx
    .cfi_restore %rbx
    popq    %rbp
    .cfi_def_cfa %rsp, 8
    .cfi_restore %rbp
    ret
.cfi_endproc

.size spmv, .-spmv
