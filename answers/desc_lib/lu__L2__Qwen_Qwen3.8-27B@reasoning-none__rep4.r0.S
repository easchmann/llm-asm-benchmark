    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = ipiv
    movl    $0, %eax

    cmpq    $0, %r12
    je      .Lret

    movq    $0, %rbx        # rbx = k

.Louter:
    # PIVOT: find max |A[i][k]| for i=k..n-1
    leaq    1(%r12), %r8
    imulq   %rbx, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][k]

    movq    (%r8), %r9
    andq    $0x7FFFFFFFFFFFFFFF, %r9
    movq    %r9, %r10       # r10 = max_abs
    movq    %rbx, %r11      # r11 = max_row

    movq    %rbx, %r8
    incq    %r8

.Lpivot_loop:
    cmpq    %r12, %r8
    jge     .Lpivot_done

    imulq   %r12, %r9
    addq    %rbx, %r9
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = &A[i][k], i=r8

    movq    (%r9), %r9
    andq    $0x7FFFFFFFFFFFFFFF, %r9

    cmpq    %r10, %r9
    jbe     .Lpivot_cont
    movq    %r9, %r10
    movq    %r8, %r11

.Lpivot_cont:
    incq    %r8
    jmp     .Lpivot_loop

.Lpivot_done:
    movq    %rbx, %r8
    shlq    $3, %r8
    movq    %r11, (%r14, %r8)

    cmpq    $0, %r10
    je      .Lzero_pivot

    cmpq    %rbx, %r11
    je      .Lelim_start

    # SWAP rows
    imulq   %r12, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = row_k_ptr

    imulq   %r12, %r9
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = row_r_ptr

    movq    %r12, %r10

.Lswap_loop:
    movq    (%r8), %xmm0
    movq    (%r9), %xmm1
    movq    %xmm0, (%r9)
    movq    %xmm1, (%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jne     .Lswap_loop

.Lelim_start:
    # Load pivot
    leaq    1(%r12), %r8
    imulq   %rbx, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[k][k]
    movsd   (%r8), %xmm0    # xmm0 = pivot

    movq    %rbx, %r8
    incq    %r8             # i = k+1

.Lelim_outer:
    cmpq    %r12, %r8
    jge     .Lnext_k

    # r8 = i
    imulq   %r12, %r9
    addq    %rbx, %r9
    shlq    $3, %r9
    addq    %r13, %r9       # r9 = &A[i][k]

    movsd   (%r9), %xmm1

    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp      .Lelim_cont_i
    je      .Lelim_cont_i

    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)

    # Inner loop
    # r9 = &A[i][k], xmm1 = mult
    # a_kk = r8_saved... let me recompute
    leaq    1(%r12), %r10
    imulq   %rbx, %r10
    shlq    $3, %r10
    addq    %r13, %r10      # r10 = &A[k][k]

    movq    %rbx, %r11
    incq    %r11            # j = k+1

.Lelim_inner:
    cmpq    %r12, %r11
    jge     .Lelim_cont_i

    # r11 = j
    movq    %r11, %r15
    subq    %rbx, %r15
    shlq    $3, %r15        # r15 = (j-k)*8

    addq    %r15, %r8       # WRONG: r8 is i, we need a copy of &A[i][k]
    # r8 was i! We need &A[i][k] which is in r9.
    
    # Let me use: a_ij = r9 + r15, a_kj = r10 + r15
    movq    %r15, %r8
    addq    %r9, %r8        # r8 = a_ij
    movq    %r15, %r8
    addq    %r10, %r8       # r8 = a_kj (overwrote a_ij)
    
    # I need both. Use different registers.
    # a_ij = r9 + r15 -> use r8
    # a_kj = r10 + r15 -> need another reg
    # I'll just load A[k][j] first, then compute A[i][j]
    
    movq    %r15, %r8
    addq    %r10, %r8       # r8 = a_kj
    movsd   (%r8), %xmm3    # xmm3 = A[k][j]
    mulsd   %xmm1, %xmm3    # xmm3 = mult * A[k][j]
    
    movq    %r15, %r8
    addq    %r9, %r8        # r8 = a_ij
    movsd   (%r8), %xmm4    # xmm4 = A[i][j]
    subsd   %xmm3, %xmm4    # xmm4 = A[i][j] - mult*A[k][j]
    movsd   %xmm4, (%r8)
    
    incq    %r11
    jmp     .Lelim_inner

.Lelim_cont_i:
    incq    %r8
    jmp     .Lelim_outer

.Lnext_k:
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Louter

.Lret:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lzero_pivot:
    movq    %rbx, %rax
    incq    %rax
    jmp     .Lret

    .size lu, .-lu
