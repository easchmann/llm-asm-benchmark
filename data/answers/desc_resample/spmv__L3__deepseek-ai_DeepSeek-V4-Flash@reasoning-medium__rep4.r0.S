    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val,
#           const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
#   y is on the stack at offset 8 (before prologue)
#
# We push 5 callee-saved registers: rbx (used for y), r12-r15 (pointers).
# After pushes, y is at 48(%rsp) (original rsp+8).

spmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r10          # nrows
    mov %rdx, %r12          # rowptr
    mov %rcx, %r13          # col
    mov %r8, %r14           # val
    mov %r9, %r15           # x
    mov 48(%rsp), %rbx      # y

    xor %ecx, %ecx          # i = 0
.Lrow_loop:
    cmp %r10, %rcx
    jge .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    mov (%r12, %rcx, 8), %rax
    mov 8(%r12, %rcx, 8), %r11

    xorpd %xmm0, %xmm0      # sum = 0.0
    cmp %rax, %r11
    je .Lstore_row          # empty row → sum stays 0

    # inner loop over nonzeros
    mov %rax, %rdx          # j = start
.Lnz_loop:
    mov (%r13, %rdx, 8), %rsi    # col[j]
    movsd (%r15, %rsi, 8), %xmm1 # x[col[j]]
    mulsd (%r14, %rdx, 8), %xmm1 # val[j] * x[col[j]]
    addsd %xmm1, %xmm0
    inc %rdx
    cmp %r11, %rdx
    jl .Lnz_loop

.Lstore_row:
    movsd %xmm0, (%rbx, %rcx, 8) # y[i] = sum
    inc %rcx
    jmp .Lrow_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size spmv, .-spmv
