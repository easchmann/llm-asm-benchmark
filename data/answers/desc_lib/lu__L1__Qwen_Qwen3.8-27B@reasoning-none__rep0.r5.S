    .text
    .globl lu
    .type lu, @function

    # lu(long n, double *A, long *ipiv)
    # System V ABI:
    #   %rdi = n
    #   %rsi = A
    #   %rdx = ipiv
    # Returns in %rax

    .section .rodata
    .align 8
.Lzero:
    .quad 0

.Lsignmask:
    .quad 0x8000000000000000

    .text
lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = A
    movq %rdx, %r14      # r14 = ipiv
    xorl %r15d, %r15d   # r15 = info = 0
    xorl %r11d, %r11d   # r11 = k = 0

.lu_outer:
    cmpq %r12, %r11
    jge .lu_done

    # Find pivot: largest |A[i][k]| for i >= k
    # We want the SMALLEST row index with the LARGEST absolute value.
    # So we need to find max |A[i][k]|, and if there are ties, pick smallest i.
    # This means: update p only if |A[i][k]| > |A[p][k]| (strictly greater)

    movq %r11, %rbx      # p = k
    movq %r11, %r10      # i = k

    # Compute |A[k][k]|
    movq %r10, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0

    # Absolute value: clear sign bit
    movsd .Lsignmask(%rip), %xmm1
    xorpd %xmm1, %xmm0    # xmm0 = |A[k][k]|
    movapd %xmm0, %xmm2   # xmm2 = best abs value so far

    incq %r10             # i = k+1

.lu_find_pivot:
    cmpq %r12, %r10
    jge .lu_found_pivot

    # Compute |A[i][k]|
    movq %r10, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0
    movsd .Lsignmask(%rip), %xmm1
    xorpd %xmm1, %xmm0    # xmm0 = |A[i][k]|
    movapd %xmm0, %xmm3

    # If |A[i][k]| > |A[p][k]|, update p
    ucomisd %xmm3, %xmm2  # compare xmm3 (new) vs xmm2 (current best)
    ja .lu_update_pivot
    jmp .lu_pivot_next

.lu_update_pivot:
    movq %r10, %rbx
    movapd %xmm3, %xmm2
.lu_pivot_next:
    incq %r10
    jmp .lu_find_pivot

.lu_found_pivot:
    # Store ipiv[k] = p
    leaq (,%r11,8), %rax
    addq %r14, %rax
    movq %rbx, (%rax)

    # Check if A[p][k] == 0
    movq %rbx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm0

    movq .Lzero(%rip), %rax
    movq %rax, %xmm1
    ucomisd %xmm1, %xmm0
    jz .lu_pivot_zero
    # If NaN, ucomisd sets ZF=1, PF=1, CF=1
    jp .lu_pivot_nonzero  # NaN -> treat as nonzero
    jmp .lu_pivot_nonzero

.lu_pivot_zero:
    testq %r15, %r15
    jnz .lu_after_pivot
    leaq 1(,%r11,1), %rax
    movq %rax, %r15
    jmp .lu_after_pivot

.lu_pivot_nonzero:
    # Swap rows k and p
    # Row k base address
    movq %r11, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r8        # r8 = base of row k

    # Row p base address
    movq %rbx, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r9        # r9 = base of row p

    # If k == p, no swap needed
    cmpq %r11, %rbx
    je .lu_skip_swap

    movq %r12, %rcx
    xorq %rdi, %rdi

.lu_swap_loop:
    testq %rcx, %rcx
    jle .lu_swap_done
    movsd (%r8,%rdi,8), %xmm0
    movsd (%r9,%rdi,8), %xmm1
    movsd %xmm1, (%r8,%rdi,8)
    movsd %xmm0, (%r9,%rdi,8)
    addq $1, %rdi
    decq %rcx
    jmp .lu_swap_loop

.lu_swap_done:
.lu_skip_swap:
    # Load A[k][k] for division (after swap, A[k][k] is at row k, col k)
    leaq (,%r11,8), %rax
    addq %r8, %rax
    movsd (%rax), %xmm0

    # For each row i from k+1 to n-1: A[i][k] = A[i][k] / A[k][k]
    leaq 1(,%r11,1), %rcx

.lu_eliminate_k:
    cmpq %r12, %rcx
    jge .lu_after_elim_k

    # A[i][k] = A[i][k] / A[k][k]
    movq %rcx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rax)

    incq %rcx
    jmp .lu_eliminate_k

.lu_after_elim_k:
    # For each row i from k+1 to n-1:
    #   For each column j from k+1 to n-1:
    #       A[i][j] = A[i][j] - A[i][k] * A[k][j]
    leaq 1(,%r11,1), %rcx

.lu_outer_i:
    cmpq %r12, %rcx
    jge .lu_after_outer

    # Load A[i][k] into xmm3
    movq %rcx, %rax
    mulq %r12
    addq %r11, %rax
    addq %r13, %rax
    movsd (%rax), %xmm3

    # Row i base
    movq %rcx, %rax
    mulq %r12
    addq %r13, %rax
    movq %rax, %r10

    leaq 1(,%r11,1), %rdi

.lu_inner_j:
    cmpq %r12, %rdi
    jge .lu_next_i

    # A[i][j] = A[i][j] - A[i][k] * A[k][j]
    # Load A[k][j]
    leaq (,%rdi,8), %rax
    addq %r8, %rax
    movsd (%rax), %xmm1    # A[k][j]

    # Load A[i][j]
    leaq (,%rdi,8), %rax
    addq %r10, %rax
    movsd (%rax), %xmm2    # A[i][j]

    # Compute A[i][k] * A[k][j]
    mulsd %xmm1, %xmm3     # xmm3 = A[i][k] * A[k][j]

    # A[i][j] -= product
    subsd %xmm3, %xmm2

    # Store back
    movsd %xmm2, (%rax)

    incq %rdi
    jmp .lu_inner_j

.lu_next_i:
    incq %rcx
    jmp .lu_outer_i

.lu_after_outer:
    incq %r11
    jmp .lu_outer

.lu_after_pivot:
    incq %r11
    jmp .lu_outer

.lu_done:
    movq %r15, %rax
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lu, .-lu
