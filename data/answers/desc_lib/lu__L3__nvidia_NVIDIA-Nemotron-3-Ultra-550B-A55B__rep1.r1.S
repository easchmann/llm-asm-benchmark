.section .text
.globl lu
.type lu, @function
.align 16

lu:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # r12 = n
    # r13 = A (base pointer)
    # r14 = ipiv
    # r15 = row_stride = n * 8 (bytes)
    # rbx = k (outer loop index)
    # rax = return value (0 initially)
    # r8, r9, r10, r11, rcx, rdx, rsi, rdi = temporaries
    # xmm6 = 1.0 constant
    # xmm7 = abs mask (0x7FFFFFFFFFFFFFFF in both lanes)
    # xmm2 = aik (scalar), ymm2 = broadcast aik
    # ymm0, ymm1 = vector temporaries

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # ipiv
    xorq    %rax, %rax          # return value = 0
    xorq    %rbx, %rbx          # k = 0

    movq    %r12, %r15
    shlq    $3, %r15            # row_stride = n * 8

    # Set up constants
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7         # abs mask low 64 bits
    vmovddup %xmm7, %xmm7       # duplicate to both 64-bit lanes
    movabsq $0x3ff0000000000000, %rax
    movq    %rax, %xmm6         # 1.0 in low 64 bits

.outer_loop:
    cmpq    %r12, %rbx
    jge     .done

    # ========== Pivot search for column k ==========
    # max_val in xmm0 (low 64 bits), p in r11
    xorpd   %xmm0, %xmm0        # max_val = 0.0
    movq    %rbx, %r11          # p = k
    movq    %rbx, %r8           # i = k

    # Address of first element in column k (row k)
    movq    %r13, %r9
    imulq   %r15, %rbx, %r10    # r10 = k * row_stride
    addq    %r10, %r9
    leaq    (%r9,%rbx,8), %r9   # r9 = &A[k][k]

.pivot_loop:
    cmpq    %r12, %r8
    jge     .pivot_done

    movsd   (%r9), %xmm1        # load A[i][k]
    andpd   %xmm7, %xmm1        # absolute value
    ucomisd %xmm0, %xmm1
    jae     .not_greater        # if max_val >= |val|, skip (CF=0 when xmm0 >= xmm1)
    movsd   %xmm1, %xmm0        # max_val = |val|
    movq    %r8, %r11           # p = i
.not_greater:
    addq    %r15, %r9           # next row same column
    incq    %r8
    jmp     .pivot_loop

.pivot_done:
    # Store pivot index
    movq    %r11, (%r14,%rbx,8)

    # Check if max_val == 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .max_nonzero

    # max_val == 0: set return value if first zero column
    testq   %rax, %rax
    jnz     .next_k
    leaq    1(%rbx), %rax       # rax = k+1
    jmp     .next_k

.max_nonzero:
    # Swap rows k and p if p != k
    cmpq    %r11, %rbx
    je      .no_swap

    # Row k start
    movq    %r13, %r9
    imulq   %r15, %rbx, %r10
    addq    %r10, %r9           # r9 = row k start
    # Row p start
    movq    %r13, %r10
    imulq   %r15, %r11, %r8
    addq    %r8, %r10           # r10 = row p start

    xorq    %r8, %r8            # column index j = 0

.swap_loop_vec:
    cmpq    %r12, %r8
    jge     .swap_done_vec
    leaq    4(%r8), %r11
    cmpq    %r12, %r11
    jg      .swap_loop_scalar

    vmovupd (%r9,%r8,8), %ymm0
    vmovupd (%r10,%r8,8), %ymm1
    vmovupd %ymm1, (%r9,%r8,8)
    vmovupd %ymm0, (%r10,%r8,8)
    addq    $4, %r8
    jmp     .swap_loop_vec

.swap_loop_scalar:
    cmpq    %r12, %r8
    jge     .swap_done
    movsd   (%r9,%r8,8), %xmm0
    movsd   (%r10,%r8,8), %xmm1
    movsd   %xmm1, (%r9,%r8,8)
    movsd   %xmm0, (%r10,%r8,8)
    incq    %r8
    jmp     .swap_loop_scalar

.swap_done_vec:
.swap_done:
.no_swap:
    # Row k start (after potential swap) in r9
    movq    %r13, %r9
    imulq   %r15, %rbx, %r10
    addq    %r10, %r9           # r9 = row k start

    # ========== Divide column k below diagonal by diagonal ==========
    # diagonal = A[k][k] at r9 + k*8
    movsd   (%r9,%rbx,8), %xmm0
    vdivsd  %xmm0, %xmm6, %xmm1 # xmm1 = 1.0 / diagonal

    # Loop i = k+1 .. n-1
    leaq    1(%rbx), %r8        # i = k+1
    movq    %r13, %r10
    imulq   %r15, %r8, %r11
    addq    %r11, %r10
    leaq    (%r10,%rbx,8), %r10 # r10 = &A[k+1][k]

.div_loop:
    cmpq    %r12, %r8
    jge     .div_done
    movsd   (%r10), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r10)
    addq    %r15, %r10
    incq    %r8
    jmp     .div_loop

.div_done:

    # ========== Rank-1 update ==========
    # Outer loop over i = k+1 .. n-1
    leaq    1(%rbx), %r8        # i = k+1

.outer_update_loop:
    cmpq    %r12, %r8
    jge     .update_done

    # Row i start
    movq    %r13, %r10
    imulq   %r15, %r8, %r11
    addq    %r11, %r10          # r10 = row i start
    # aik = A[i][k] (already divided)
    movsd   (%r10,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [aik, aik, aik, aik]

    # Inner loop over j = k+1 .. n-1
    leaq    1(%rbx), %r11       # j = k+1

.vec_update_loop:
    leaq    4(%r11), %rcx
    cmpq    %r12, %rcx
    jg      .scalar_update_loop

    vmovupd (%r9,%r11,8), %ymm0     # row_k chunk
    vmovupd (%r10,%r11,8), %ymm1    # row_i chunk
    vmulpd  %ymm2, %ymm0, %ymm0     # aik * row_k
    vsubpd  %ymm0, %ymm1, %ymm1     # row_i - aik*row_k
    vmovupd %ymm1, (%r10,%r11,8)
    addq    $4, %r11
    jmp     .vec_update_loop

.scalar_update_loop:
    cmpq    %r12, %r11
    jge     .update_row_done
    movsd   (%r9,%r11,8), %xmm0
    movsd   (%r10,%r11,8), %xmm1
    mulsd   %xmm2, %xmm0            # aik * row_k[j]
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%r11,8)
    incq    %r11
    jmp     .scalar_update_loop

.update_row_done:
    incq    %r8
    jmp     .outer_update_loop

.update_done:

.next_k:
    incq    %rbx
    jmp     .outer_loop

.done:
    # Clean up AVX state before return
    vzeroupper

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
