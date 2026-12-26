/*
 * spmv: y = A * x where A is in CSR format.
 * Arguments:
 *   rdi: nrows
 *   rsi: ncols (unused)
 *   rdx: rowptr (nrows+1 entries)
 *   rcx: col
 *   r8:  val
 *   r9:  x
 *   stack: y (at rbp+16)
 */
.text
.globl spmv
spmv:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          # r12 = nrows
    movq  %rdx, %r14          # r14 = rowptr
    movq  %rcx, %r15          # r15 = col
    movq  16(%rbp), %r11      # r11 = y

    xorl  %r10d, %r10d        # i = 0

.Lrow_loop:
    cmpq  %r12, %r10
    jge   .Ldone

    # rbx = rowptr[i], r13 = rowptr[i+1]
    movq  (%r14,%r10,8), %rbx
    movq  8(%r14,%r10,8), %r13

    xorpd %xmm0, %xmm0        # sum = 0.0

    movq  %rbx, %rax          # j = start

.Linner_loop:
    cmpq  %r13, %rax
    jge   .Lstore

    # idx = col[j]
    movq  (%r15,%rax,8), %rdx
    movsd (%r9,%rdx,8), %xmm1     # x[col[j]]
    mulsd (%r8,%rax,8), %xmm1     # x[col[j]] * val[j]
    addsd %xmm1, %xmm0            # sum += product

    incq  %rax
    jmp   .Linner_loop

.Lstore:
    movsd %xmm0, (%r11,%r10,8)    # y[i] = sum
    incq  %r10
    jmp   .Lrow_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
