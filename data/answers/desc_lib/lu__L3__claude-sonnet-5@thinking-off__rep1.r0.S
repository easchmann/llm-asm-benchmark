.globl lu
.text
.align 16
lu:
    # rdi = n, rsi = A, rdx = ipiv
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r15      # n
    movq %rsi, %r14       # A
    movq %rdx, %r13       # ipiv
    xor %r12, %r12         # r12 = result (0 default)
    movq $1, %rbp          # flag: result not yet set (we track via r12=0 and a found flag)
    xor %ebp, %ebp          # ebp = found flag (0 = not found yet)

    xor %rcx, %rcx          # k = 0
k_loop:
    cmp %r15, %rcx
    jge done

    # find pivot row p in [k, n-1] with max abs(A[row*n + k])
    movq %rcx, %r8          # p = k (best row)
    movq %rcx, %r9           # row = k
    xor %rax, %rax
    # load A[k*n+k] abs into xmm0 as current best
    movq %rcx, %r10
    imulq %r15, %r10
    addq %rcx, %r10          # idx = k*n + k
    movsd (%r14, %r10, 8), %xmm0
    movq %xmm0, %rax
    btr $63, %rax            # clear sign bit -> abs value as bits
    movq %rax, %xmm1
    movapd %xmm1, %xmm0       # xmm0 = best abs value

    movq %rcx, %r9
    incq %r9                  # row = k+1
find_loop:
    cmp %r15, %r9
    jge find_done
    movq %r9, %r10
    imulq %r15, %r10
    addq %rcx, %r10
    movsd (%r14, %r10, 8), %xmm2
    movq %xmm2, %rax
    btr $63, %rax
    movq %rax, %xmm3          # xmm3 = abs(candidate)

    # compare xmm3 > xmm0
    comisd %xmm0, %xmm3
    jbe not_better
    movapd %xmm3, %xmm0
    movq %r9, %r8
not_better:
    incq %r9
    jmp find_loop

find_done:
    movq %r8, (%r13, %rcx, 8)   # ipiv[k] = p

    # check if pivot value is zero: xmm0 holds abs(best)
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm0
    jne pivot_nonzero
    # pivot is zero: record result if not already found
    test %ebp, %ebp
    jnz skip_record
    movq %rcx, %r12
    incq %r12
    movl $1, %ebp
skip_record:
    jmp next_k

pivot_nonzero:
    # swap rows k and p (full length n), if k != p
    cmp %rcx, %r8
    je no_swap
    movq %rcx, %r9
    imulq %r15, %r9
    movq %r8, %r10
    imulq %r15, %r10
    # r9 = k*n, r10 = p*n  (offsets in elements)
    xor %r11, %r11
swap_loop:
    cmp %r15, %r11
    jge swap_done
    movq %r9, %rax
    addq %r11, %rax
    movq %r10, %rdx
    addq %r11, %rdx
    movsd (%r14, %rax, 8), %xmm5
    movsd (%r14, %rdx, 8), %xmm6
    movsd %xmm6, (%r14, %rax, 8)
    movsd %xmm5, (%r14, %rdx, 8)
    incq %r11
    jmp swap_loop
swap_done:
no_swap:

    # compute row k base offset and diag value
    movq %rcx, %r9
    imulq %r15, %r9
    addq %rcx, %r9             # idx of diag element = k*n+k
    movsd (%r14, %r9, 8), %xmm7   # diag value

    # for each row i = k+1..n-1
    movq %rcx, %rbx
    incq %rbx                   # i = k+1
elim_row_loop:
    cmp %r15, %rbx
    jge elim_done

    movq %rbx, %r10
    imulq %r15, %r10
    addq %rcx, %r10              # idx = i*n + k
    movsd (%r14, %r10, 8), %xmm1  # A[i][k]
    divsd %xmm7, %xmm1            # factor = A[i][k] / diag
    movsd %xmm1, (%r14, %r10, 8)  # store factor into A[i][k]

    # subtract factor * row k from row i, for columns j = k+1..n-1
    movq %rcx, %r8
    incq %r8                      # j = k+1
    movq %rbx, %r9
    imulq %r15, %r9
    addq %r8, %r9                 # idx_i = i*n + j
    movq %rcx, %r11
    imulq %r15, %r11
    addq %r8, %r11                # idx_k = k*n + j

elim_col_loop:
    cmp %r15, %r8
    jge elim_col_done
    movsd (%r14, %r11, 8), %xmm2   # A[k][j]
    mulsd %xmm1, %xmm2              # factor * A[k][j]
    movsd (%r14, %r9, 8), %xmm3     # A[i][j]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r14, %r9, 8)
    incq %r9
    incq %r11
    incq %r8
    jmp elim_col_loop
elim_col_done:

    incq %rbx
    jmp elim_row_loop

elim_done:
next_k:
    incq %rcx
    jmp k_loop

done:
    movq %r12, %rax
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
