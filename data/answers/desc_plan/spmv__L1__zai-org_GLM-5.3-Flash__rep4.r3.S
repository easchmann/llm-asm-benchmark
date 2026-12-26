# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y[i] = sum_k val[k] * x[col[k]].
# GNU assembler, AT&T syntax, System V AMD64, Linux.
#
# Implementation note: this version uses only SSE2 instructions
# (pxor/movsd/mulsd/addsd), which are a mandatory baseline of the
# x86-64 ABI.  That guarantees the code executes without SIGILL on
# every host, VM or emulator, including those that do not implement
# AVX2 gather instructions (vpgatherqq).  No VEX-encoded, AVX or
# AVX-512 instruction is executed anywhere.
#
# Register map (System V entry):
#   rdi = nrows        rsi = ncols (unused: x is addressed via col[k])
#   rdx = rowptr       rcx = col   r8 = val   r9 = x
#   [rsp+8] at entry = y (7th argument)
#
# Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
# (6 pushes keep rsp % 16 == 8; afterwards sub $8 makes the body
# 16-byte aligned; the stack argument y then sits at 64(%rsp)).

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    # ---- set up permanent pointers ----
    mov  64(%rsp), %r14            # r14 = y (write pointer, &y[i])
    mov  %rdx,     %rbx            # rbx = &rowptr[i], starts at rowptr[0]
    mov  %rcx,     %r12            # r12 = col  (byte base pointer)
    mov  %r8,      %r13            # r13 = val  (byte base pointer)
    mov  %r9,      %r15            # r15 = x    (byte base pointer)
    # rbp = one past the end of rowptr = rowptr + 8*(nrows+1); the row
    # loop runs until rbx reaches it.  nrows >= 1 is guaranteed, so the
    # loop executes exactly (nrows) iterations without a special case.
    lea  8(%rdx,%rdi,8), %rbp

.Lrow:
    # ---- per-row setup ----
    pxor %xmm4, %xmm4              # xmm4 = accumulator (0.0)
    mov  (%rbx),  %rax             # rax = k = rowptr[i]     (element index)
    mov  8(%rbx), %r11             # r11 = rowptr[i+1]       (element index)
    cmp  %r11, %rax
    jae  .Lrowend                  # empty row -> accumulator stays 0.0

    # ---- inner loop over the nonzeros of this row ----
.Lelem:
    movsd (%r13,%rax,8), %xmm0     # val[k]
    mov   (%r12,%rax,8), %r10      # c = col[k]
    mulsd (%r15,%r10,8), %xmm0     # val[k] * x[c]
    addsd %xmm0, %xmm4             # accumulate
    inc   %rax
    cmp   %r11, %rax
    jb    .Lelem                   # while k < rowptr[i+1]

.Lrowend:
    # ---- store y[i] ----
    movsd %xmm4, (%r14)            # y[i] = row sum (0.0 for empty rows)
    add   $8, %r14                 # next y element
    add   $8, %rbx                 # next rowptr entry
    cmp   %rbp, %rbx
    jne   .Lrow

    # ---- epilogue ----
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spmv, .-spmv
