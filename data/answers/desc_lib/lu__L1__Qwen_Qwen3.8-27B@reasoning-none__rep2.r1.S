.file   "lu.s"
.text
.globl  lu
.p2align 4
.type   lu, @function

lu:
    # Arguments: n in rdi (long), A in rsi (double*), ipiv in rdx (long*)
    # Return: info in rax

    # Save arguments
    movq    r12, rdi        # r12 = n
    movq    r13, rsi        # r13 = A
    movq    r14, rdx        # r14 = ipiv
    xorq    rax, rax        # info = 0
    xorq    r15, r15        # k = 0

.outer:
    cmpq    r15, r12        # k >= n?
    jge     .ret

    # Find pivot: largest |A[i][k]| for i >= k
    # Start with i = k
    leaq    r9, [r13 + r15*8]
    addq    r9, r15         # A[k*n + k] = A[k*n] + k
    movsd   xmm0, [r9]
    andpd   xmm0, [rip + .LabsMask]
    movapd  xmm1, xmm0      # best_val
    movq    r8, r15         # best_row = k

    movq    rcx, r15
    incq    rcx
    cmpq    rcx, r12
    jge     .found_pivot
.scan:
    leaq    r9, [r13 + rcx*8]
    addq    r9, r15
    movsd   xmm2, [r9]
    andpd   xmm2, [rip + .LabsMask]
    comisd  xmm2, xmm1
    jbe     .next_scan
    movapd  xmm1, xmm2
    movq    r8, rcx
.next_scan:
    incq    rcx
    cmpq    rcx, r12
    jl      .scan

.found_pivot:
    # ipiv[k] = r8 (p)
    leaq    r9, [r14 + r15*8]
    movq    [r9], r8

    # Check if A[p][k] == 0
    leaq    r9, [r13 + r8*8]
    addq    r9, r15
    movsd   xmm3, [r9]
    ucomisd xmm3, [rip + .LZero]
    jp      .has_pivot
    jz      .no_pivot

.no_pivot:
    testq   rax, rax
    jne     .next_k
    movq    rax, r15
    incq    rax
    jmp     .next_k

.has_pivot:
    # Swap rows k and p of A (n doubles each)
    leaq    r9, [r13 + r15*8]    # row k
    leaq    r10, [r13 + r8*8]    # row p
    xorq    rdx, rdx
    movq    rcx, r12
    testq   rcx, rcx
    jz      .after_swap
.do_swap:
    movq    rsi, [r9]
    movq    rdi, [r10]
    movq    [r9], rdi
    movq    [r10], rsi
    addq    r9, 8
    addq    r10, 8
    incq    rdx
    cmpq    rdx, rcx
    jl      .do_swap

.after_swap:
    # Get pivot value A[k][k] (after swap, this is the pivot)
    leaq    r9, [r13 + r15*8]
    addq    r9, r15
    movsd   xmm4, [r9]

    # Scale rows k+1 to n-1: A[i][k] /= A[k][k]
    movq    rcx, r15
    incq    rcx
    cmpq    rcx, r12
    jge     .done_scale
.scale_col:
    leaq    r9, [r13 + rcx*8]
    addq    r9, r15
    movsd   xmm5, [r9]
    divsd   xmm5, xmm4
    movsd   [r9], xmm5
    incq    rcx
    cmpq    rcx, r12
    jl      .scale_col

.done_scale:
    # Update submatrix: A[i][j] -= A[i][k] * A[k][j] for i,j > k
    movq    rcx, r15
    incq    rcx
    cmpq    rcx, r12
    jge     .next_k
.update_rows:
    leaq    r9, [r13 + rcx*8]
    addq    r9, r15
    movsd   xmm5, [r9]          # A[i][k]

    movq    rdx, r15
    incq    rdx
    cmpq    rdx, r12
    jge     .next_row
.update_cols:
    leaq    r10, [r13 + rcx*8]
    addq    r10, rdx            # A[i][j]
    leaq    r11, [r13 + r15*8]
    addq    r11, rdx            # A[k][j]
    movsd   xmm6, [r11]
    mulsd   xmm6, xmm5
    movsd   xmm7, [r10]
    subsd   xmm7, xmm6
    movsd   [r10], xmm7
    incq    rdx
    cmpq    rdx, r12
    jl      .update_cols
.next_row:
    incq    rcx
    cmpq    rcx, r12
    jl      .update_rows

.next_k:
    incq    r15
    jmp     .outer

.ret:
    ret

    .align 16
.LabsMask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .align 8
.LZero:
    .double 0.0

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
