/*
 * spmv - Sparse Matrix-Vector multiplication (CSR format)
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax)
 */

    .globl spmv
    .text
    .p2align 4

spmv:
    # Arguments (System V AMD64):
    #   %rdi  = nrows
    #   %rsi  = ncols (unused)
    #   %rdx  = rowptr
    #   %rcx  = col
    #   %r8   = val
    #   %r9   = x
    #   [rsp+8] = y

    mov     8(%rsp), %r10              # r10 = y

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Set up pointer registers
    mov     %rdx, %r12                 # r12 = rowptr
    mov     %rcx, %r13                 # r13 = col
    mov     %r8,  %r14                 # r14 = val
    mov     %r9,  %r15                 # r15 = x
    # %rdi = nrows, %r10 = y

    xor     %ebx, %ebx                 # i = 0

.Lrow_loop:
    cmp     %rdi, %rbx
    jae     .Ldone

    # Load row boundaries
    mov     (%r12, %rbx, 8), %r11     # r11 = rowptr[i]  (start / inner loop counter)
    mov     8(%r12, %rbx, 8), %rax    # rax = rowptr[i+1] (end)

    # Initialize 4 independent FP accumulators
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # Empty row: result is 0.0, skip inner loop
    cmp     %rax, %r11
    je      .Lrow_end

    # ========== 4-way unrolled inner loop ==========
.Linner4:
    # Guard: need at least 4 elements remaining (r11 + 4 <= rax)
    lea     4(%r11), %rdx
    cmp     %rax, %rdx
    ja      .Linner_tail

    # Load 4 column indices
    mov     (%r13, %r11, 8), %rcx     # col[k]
    mov     8(%r13, %r11, 8), %r8     # col[k+1]
    mov     16(%r13, %r11, 8), %r9    # col[k+2]
    mov     24(%r13, %r11, 8), %rdx   # col[k+3]

    # Load 4 x values (independent random accesses)
    movsd   (%r15, %rcx, 8), %xmm4    # x[col[k]]
    movsd   (%r15, %r8, 8), %xmm5     # x[col[k+1]]
    movsd   (%r15, %r9, 8), %xmm6     # x[col[k+2]]
    movsd   (%r15, %rdx, 8), %xmm7    # x[col[k+3]]

    # Multiply by val and accumulate (4 independent chains)
    mulsd   (%r14, %r11, 8), %xmm4
    addsd   %xmm4, %xmm0

    mulsd   8(%r14, %r11, 8), %xmm5
    addsd   %xmm5, %xmm1

    mulsd   16(%r14, %r11, 8), %xmm6
    addsd   %xmm6, %xmm2

    mulsd   24(%r14, %r11, 8), %xmm7
    addsd   %xmm7, %xmm3

    add     $4, %r11
    jmp     .Linner4

    # ========== Tail: handle remaining 0-3 elements ==========
.Linner_tail:
    cmp     %rax, %r11
    jae     .Lcombine

    mov     (%r13, %r11, 8), %rcx
    movsd   (%r15, %rcx, 8), %xmm4
    mulsd   (%r14, %r11, 8), %xmm4
    addsd   %xmm4, %xmm0
    inc     %r11
    jmp     .Linner_tail

    # ========== Reduce 4 accumulators to 1 ==========
.Lcombine:
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    # ========== Store result ==========
.Lrow_end:
    movsd   %xmm0, (%r10, %rbx, 8)    # y[i] = s
    inc     %rbx
    jmp     .Lrow_loop

    # ========== Epilogue ==========
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
