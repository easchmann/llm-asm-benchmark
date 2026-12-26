    .text
    .globl lu
    .type lu, @function

lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Input: %rdi=n, %rsi=A, %rdx=ipiv
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = A (base)
    movq    %rdx, %r13      # r13 = ipiv (base)

    # info = 0
    xorl    %ebp, %ebp      # rbp = info

    # k = 0
    xorl    %r14d, %r14d    # r14 = k

.Louter:
    cmpq    %rbx, %r14
    jge     .Ldone

    # Find pivot: p = argmax_{i=k..n-1} |A[i][k]|
    movq    %r14, %r15      # p = k

    # max_val = |A[k][k]|
    # A[k][k] is at element index k*n + k
    movq    %rbx, %rax
    imulq   %r14, %rax      # rax = k*n
    addq    %r14, %rax      # rax = k*n + k
    movsd   (%r12, %rax, 8), %xmm0
    andpd   .Lsign_mask(%rip), %xmm0  # xmm0 = |A[k][k]|

    # max_val
    movapd  %xmm0, %xmm3

    # Loop i = k+1 to n-1
    movq    %r14, %r11      # r11 = k+1
    addq    $1, %r11
.Lfind_pivot:
    cmpq    %rbx, %r11
    jge     .Lfound_pivot

    # A[i][k] at element index i*n + k
    movq    %rbx, %rax
    imulq   %r11, %rax      # rax = i*n
    addq    %r14, %rax      # rax = i*n + k
    movsd   (%r12, %rax, 8), %xmm1
    andpd   .Lsign_mask(%rip), %xmm1  # xmm1 = |A[i][k]|

    # Compare with max_val
    cmpltsd %xmm3, %xmm1
    jle     .Lnext_i

    # |A[i][k]| > max_val
    movq    %r11, %r15      # p = i
    movapd  %xmm1, %xmm3    # max_val = |A[i][k]|
.Lnext_i:
    addq    $1, %r11
    jmp     .Lfind_pivot

.Lfound_pivot:
    # ipiv[k] = p
    movq    %r15, (%r13, %r14, 8)

    # Check if A[p][k] == 0
    # A[p][k] at element index p*n + k
    movq    %rbx, %rax
    imulq   %r15, %rax      # rax = p*n
    addq    %r14, %rax      # rax = p*n + k
    movsd   (%r12, %rax, 8), %xmm0

    # Check if A[p][k] == 0.0
    # Compare xmm0 with 0.0
    xorpd   %xmm1, %xmm1
    cmpltsd %xmm0, %xmm1    # if 0.0 < A[p][k], i.e., A[p][k] > 0
    je      .Lzero_pivot    # if not (A[p][k] > 0) and not (0.0 > A[p][k]) then A[p][k] == 0
    # Check if A[p][k] < 0.0
    cmpltsd %xmm1, %xmm0    # if A[p][k] < 0.0
    jne     .Lnonzero_pivot # if A[p][k] < 0, it's not zero
    # A[p][k] is neither > 0 nor < 0, so it must be 0
    jmp     .Lzero_pivot

.Lnonzero_pivot:
    # A[p][k] != 0: swap rows if needed, then eliminate
    # If p != k, swap rows k and p
    cmpq    %r14, %r15
    je      .Ldo_eliminate

    # Swap rows k and p
    xorl    %eax, %eax
.Lswap_loop:
    cmpq    %rbx, %rax
    jge     .Ldo_eliminate

    # A[k][j] at k*n+j, A[p][j] at p*n+j
    movq    %rbx, %rcx
    imulq   %r14, %rcx      # rcx = k*n
    addq    %rax, %rcx      # rcx = k*n + j

    movq    %rbx, %r8
    imulq   %r15, %r8       # r8 = p*n
    addq    %rax, %r8       # r8 = p*n + j

    movsd   (%r12, %rcx, 8), %xmm0
    movsd   (%r12, %r8, 8), %xmm1
    movsd   %xmm0, (%r12, %r8, 8)
    movsd   %xmm1, (%r12, %rcx, 8)

    addq    $1, %rax
    jmp     .Lswap_loop

.Ldo_eliminate:
    # pivot = A[k][k]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %r14, %rax
    movsd   (%r12, %rax, 8), %xmm4  # xmm4 = pivot

    # For i = k+1 to n-1: A[i][k] /= pivot
    movq    %r14, %r11      # r11 = k+1
    addq    $1, %r11
.Ldiv_loop:
    cmpq    %rbx, %r11
    jge     .Lupdate_submat

    # A[i][k] at i*n + k
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movsd   (%r12, %rax, 8), %xmm0
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r12, %rax, 8)

    addq    $1, %r11
    jmp     .Ldiv_loop

.Lupdate_submat:
    # For i = k+1 to n-1:
    #   For j = k+1 to n-1:
    #       A[i][j] -= A[i][k] * A[k][j]
    movq    %r14, %r11      # r11 = k+1
    addq    $1, %r11
.Lrow_loop:
    cmpq    %rbx, %r11
    jge     .Lnext_k

    # Load A[i][k] (already divided)
    movq    %rbx, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    movsd   (%r12, %rax, 8), %xmm5  # xmm5 = A[i][k]

    # For j = k+1 to n-1
    movq    %r14, %r10
    addq    $1, %r10        # r10 = k+1
.Lcol_loop:
    cmpq    %rbx, %r10
    jge     .Lnext_row

    # A[k][j] at k*n+j
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r10, %rcx
    movsd   (%r12, %rcx, 8), %xmm0  # xmm0 = A[k][j]

    # A[i][j] at i*n+j
    movq    %rbx, %r8
    imulq   %r11, %r8
    addq    %r10, %r8
    movsd   (%r12, %r8, 8), %xmm1  # xmm1 = A[i][j]

    # A[i][j] -= A[i][k] * A[k][j]
    movapd  %xmm5, %xmm6
    mulsd   %xmm0, %xmm6    # xmm6 = A[i][k] * A[k][j]
    subsd   %xmm6, %xmm1
    movsd   %xmm1, (%r12, %r8, 8)

    addq    $1, %r10
    jmp     .Lcol_loop
.Lnext_row:
    addq    $1, %r11
    jmp     .Lrow_loop

.Lnext_k:
    addq    $1, %r14
    jmp     .Louter

.Lzero_pivot:
    testl   %ebp, %ebp
    jne     .Lnext_k2
    movq    %r14, %rax
    addq    $1, %rax
    movq    %rax, %rbp
.Lnext_k2:
    addq    $1, %r14
    jmp     .Louter

.Ldone:
    movq    %rbp, %rax

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lsign_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0xFFFFFFFFFFFFFFFF

    .section .note.GNU-stack,"",@progbits
