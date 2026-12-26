    .text
    .globl spmv
    .type spmv, @function

/*
    Signature:
        void spmv(long nrows, long ncols, const long *rowptr,
                  const long *col, const double *val,
                  const double *x, double *y)

    Register mapping (System V):
        rdi = nrows
        rsi = ncols
        rdx = rowptr
        rcx = col
        r8  = val
        r9  = x
        r11 = y (from stack)

    Purpose:
        y[i] = sum_{j=rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]]
*/

spmv:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %rbp

    // Retrieve y pointer from the stack
    // At this point, 4 push operations (32 bytes) have been executed.
    // Original SP was %rsp+32, and y was at %rsp+32+8 (return address is 8 bytes).
    movq    40(%rsp), %r11  // r11 = y

    // Initialize row counter
    xorq    %r12, %r12      // r12 = row index i = 0

.Lloop_rows:
    cmpq    %rdi, %r12      // compare i with nrows
    jge     .Ldone          // if i >= nrows, done

    // Compute start and end indices for the current row
    leaq    (%r12, %r12), %rbx
    movq    (%rdx, %rbx, 8), %rbp   // rbp = rowptr[i]
    
    // Load rowptr[i+1]
    movq    8(%rdx, %rbx, 8), %rbx  // rbx = rowptr[i+1]

    // y[i] = 0.0
    movq    $0, (%r11, %r12, 8)

.Lloop_vals:
    cmpq    %rbp, %rbx
    je      .Lnext_row

    // Load index and value
    leaq    (%rbp, %rbp), %r13
    movq    (%rcx, %r13, 8), %r13   // r13 = col[j]
    movsd   (%r8, %rbp, 8), %xmm1   // xmm1 = val[j]
    movsd   (%r9, %r13, 8), %xmm2   // xmm2 = x[col[j]]

    // y[i] += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, (%r11, %r12, 8)

    incq    %rbp
    jmp     .Lloop_vals

.Lnext_row:
    incq    %r12
    jmp     .Lloop_rows

.Ldone:
    // Epilogue
    popq    %rbp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
