.text
.globl cholesky
cholesky:
    # rdi = n, rsi = A
    # We'll use:
    #   r8  = i (row index)
    #   r9  = j (col index)
    #   r10 = k (inner loop index)
    #   r11 = n (copy)
    #   xmm0-15 for calculations

    movq %rdi, %r11
    testq %r11, %r11
    jle .Lret0                  # n <= 0, return 0

    xorl %r8d, %r8d             # i = 0
.Li_loop:
    leaq (%rdi,%r8,8), %r12    # r12 = n * 8 * i  (for row i offset)
    # Diagonal element A[i,i]
    movsd (%rsi,%r12,8), %xmm0 # A[i][i] original
    xorps %xmm1, %xmm1
    cmpl $0, %r8d
    je .Ldiag_no_sub            # if i==0 no subtraction
  
    xorl %r10d, %r10d          # k = 0
.Ldiag_sub_loop:
    # subtract L[i][k]^2
    movsd (%rsi,%r12,8), %xmm2 # load current diag value
    # compute L[i][k] from stored lower triangle: index i*n + k
    leaq (%rdi,%r8,8), %r13    # r13 = n*8*i
    movq %rdi, %rax
    imulq %r8, %rax            # n*i
    leaq (%rax,%r10), %r14     # i*n + k
    movsd (%rsi,%r14,8), %xmm3 # L[i][k]
    mulsd %xmm3, %xmm3         # sq
    subsd %xmm3, %xmm2         # subtract
    movsd %xmm2, (%rsi,%r12,8) # update diag until done
    incq %r10
    cmpq %r8, %r10
    jl .Ldiag_sub_loop

.Ldiag_no_sub:
    # check positive
    movsd (%rsi,%r12,8), %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jbe .Lnot_pos_def          # if <=0 not positive definite

    sqrtsd %xmm4, %xmm4        # sqrt
    movsd %xmm4, (%rsi,%r12,8) # store L[i][i]

    # Now j from i+1 to n-1
    leaq 1(%r8), %r9           # j = i+1
.Lj_loop:
    cmpq %r11, %r9
    jge .Lnext_i
    # compute L[j][i] = (A[j][i] - sum_{k=0}^{i-1} L[j][k]*L[i][k]) / L[i][i]
    # j*n + i
    movq %rdi, %rax
    imulq %r9, %rax            # n*j
    addq %r8, %rax             # n*j + i
    movsd (%rsi,%rax,8), %xmm6 # A[j][i]

    cmpl $0, %r8d
    je .Lno_sum

    xorl %r10d, %r10d
    xorpd %xmm7, %xmm7         # sum = 0
.Lsum_loop:
    # L[j][k] * L[i][k]
    movq %rdi, %rcx
    imulq %r9, %rcx
    addq %r10, %rcx            # n*j + k
    movsd (%rsi,%rcx,8), %xmm8
    movq %rdi, %rdx
    imulq %r8, %rdx
    addq %r10, %rdx            # n*i + k
    movsd (%rsi,%rdx,8), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    incq %r10
    cmpq %r8, %r10
    jl .Lsum_loop

    subsd %xmm7, %xmm6         # A[j][i] - sum

.Lno_sum:
    # divide by L[i][i]
    movsd (%rsi,%r12,8), %xmm10
    divsd %xmm10, %xmm6
    # store
    movsd %xmm6, (%rsi,%rax,8)

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    cmpq %r11, %r8
    jl .Li_loop

    xorl %eax, %eax
    ret

.Lnot_pos_def:
    # return k+1 where k is current i
    leaq 1(%r8), %rax
    ret

.Lret0:
    xorl %eax, %eax
    ret
