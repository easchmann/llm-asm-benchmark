.text
.globl spmv
.type spmv, @function

spmv:
    # ------------------------------------------------------------
    # Prologue: load 7th argument (y) before touching stack,
    # then save callee-saved registers.
    # ------------------------------------------------------------
    movq    8(%rsp), %r10          # y = 7th argument (on stack)

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Move arguments into callee-saved registers for the whole run.
    # ------------------------------------------------------------
    movq    %rdi, %rbp             # nrows
    movq    %rdx, %r12             # rowptr
    movq    %rcx, %r13             # col
    movq    %r8,  %r14             # val
    movq    %r9,  %r15             # x

    xorq    %rbx, %rbx             # i = 0

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. nrows-1
    # ------------------------------------------------------------
.Louter:
    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r12,%rbx,8), %rax    # start index k
    movq    8(%r12,%rbx,8), %r11   # end index (exclusive)

    xorpd   %xmm0, %xmm0           # accumulator = 0.0

    cmpq    %rax, %r11
    je      .Lstore                # empty row -> skip inner loop

    # --------------------------------------------------------
    # Inner loop: k = start .. end-1
    # --------------------------------------------------------
.Linner:
    # col_k = col[k]
    movq    (%r13,%rax,8), %rdi    # use %rdi as temporary for column index

    # val_k = val[k]
    movsd   (%r14,%rax,8), %xmm1

    # x_val = x[col_k]
    movsd   (%r15,%rdi,8), %xmm2

    # multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax                   # k++
    cmpq    %rax, %r11
    jne     .Linner

    # --------------------------------------------------------
    # Store y[i] = accumulator
    # --------------------------------------------------------
.Lstore:
    movsd   %xmm0, (%r10,%rbx,8)

    incq    %rbx                   # i++
    cmpq    %rbx, %rbp
    jne     .Louter

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
