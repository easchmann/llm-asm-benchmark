.section .text
.globl spmv
.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # RDI = nrows
    # RSI = ncols (unused)
    # RDX = rowptr
    # RCX = col
    # R8  = val
    # R9  = x
    # [RSP+48] = y  (after pushing 6 registers, original RSP+8 becomes RSP+48)

    movq    %rdi, %rbx        # nrows
    movq    %rdx, %r12        # rowptr
    movq    %rcx, %r13        # col
    movq    %r8,  %r14        # val
    movq    %r9,  %r15        # x
    movq    48(%rsp), %rbp    # y

    testq   %rbx, %rbx
    jle     .Lend_rows

    xorq    %rax, %rax        # row index i = 0

.Lrow_loop:
    # rowptr[i] and rowptr[i+1]
    movq    (%r12,%rax,8), %rdi       # start = rowptr[i]
    movq    8(%r12,%rax,8), %rsi      # end   = rowptr[i+1]
    cmpq    %rdi, %rsi
    je      .Lempty_row               # if start == end, row is empty

    xorpd   %xmm0, %xmm0              # sum = 0.0

.Linner_loop:
    # Load col[j] and val[j]
    movq    (%r13,%rdi,8), %rcx       # col[j]
    movsd   (%r14,%rdi,8), %xmm1      # val[j]
    # Load x[col[j]]
    movsd   (%r15,%rcx,8), %xmm2      # x[col[j]]
    # Multiply and accumulate
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdi
    cmpq    %rdi, %rsi
    jne     .Linner_loop

    # Store sum to y[i]
    movsd   %xmm0, (%rbp,%rax,8)

.Lempty_row:
    incq    %rax
    cmpq    %rax, %rbx
    jne     .Lrow_loop

.Lend_rows:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
