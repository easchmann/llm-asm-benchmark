.text
.globl cholesky
cholesky:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r11           # r11 = n
    testq %r11, %r11
    jle .Lret0                # n <= 0, return 0

    xorl %r8d, %r8d           # i = 0

.Li_loop:
    # r12 = n * 8 * i  (byte offset for row i)
    movq %rdi, %rax
    imulq %r8, %rax           # n*i
    leaq (%rax,%rax,8), %r12  # r12 = 9*(n*i) ???  Actually need 8*(n*i)
    # Correct: r12 = 8 * n * i
    movq %rdi, %rax
    imulq %r8, %rax           # n*i
    shlq $3, %rax             # 8*n*i
    movq %rax, %r12

    # Compute diagonal element A[i,i] = sqrt( A[i,i] - sum_{k=0}^{i-1} L[i,k]^2 )
    # Original A[i,i] location: rsi + r12 + 8*i
    leaq (%r12,%r8,8), %rbx
    movsd (%rsi,%rbx), %xmm0  # A[i][i]

    xorps %xmm1, %xmm1
    testq %r8, %r8
    je .Ldiag_no_sub          # if i==0 no subtraction

    xorl %r10d, %r10d         # k = 0
    xorpd %xmm7, %xmm7        # sum = 0
.Ldiag_sub_loop:
    # L[i][k] index = i*n + k
    movq %rdi, %rax
    imulq %r8, %rax           # n*i
    addq %r10, %rax           # n*i + k
    movsd (%rsi,%rax,8), %xmm3 # L[i][k]
    mulsd %xmm3, %xmm3        # L[i][k]^2
    addsd %xmm3, %xmm7        # sum += L[i][k]^2
    incq %r10
    cmpq %r8, %r10
    jl .Ldiag_sub_loop

    subsd %xmm7, %xmm0        # A[i][i] - sum

.Ldiag_no_sub:
    # Check positive definite
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm0
    jbe .Lnot_pos_def         # if <=0 not positive definite

    sqrtsd %xmm0, %xmm0       # sqrt
    # Store L[i][i]
    leaq (%r12,%r8,8), %rbx
    movsd %xmm0, (%rsi,%rbx)

    # Now compute L[j][i] for j = i+1 to n-1
    leaq 1(%r8), %r9          # j = i+1
.Lj_loop:
    cmpq %r11, %r9
    jge .Lnext_i

    # Compute L[j][i] = (A[j][i] - sum_{k=0}^{i-1} L[j][k]*L[i][k]) / L[i][i]
    # j*n + i
    movq %rdi, %rax
    imulq %r9, %rax           # n*j
    addq %r8, %rax            # n*j + i
    movq %rax, %r15           # save index for later

    movsd (%rsi,%rax,8), %xmm6 # A[j][i]

    testq %r8, %r8
    je .Lno_sum

    xorl %r10d, %r10d
    xorpd %xmm8, %xmm8        # sum = 0
.Lsum_loop:
    # L[j][k] at (j*n + k) and L[i][k] at (i*n + k)
    movq %rdi, %rax
    imulq %r9, %rax           # n*j
    addq %r10, %rax           # n*j + k
    movsd (%rsi,%rax,8), %xmm9   # L[j][k]

    movq %rdi, %rax
    imulq %r8, %rax           # n*i
    addq %r10, %rax           # n*i + k
    movsd (%rsi,%rax,8), %xmm10  # L[i][k]

    mulsd %xmm9, %xmm10       # L[j][k]*L[i][k]
    addsd %xmm10, %xmm8       # sum += ...
    incq %r10
    cmpq %r8, %r10
    jl .Lsum_loop

    subsd %xmm8, %xmm6        # A[j][i] - sum

.Lno_sum:
    # Divide by L[i][i]
    leaq (%r12,%r8,8), %rbx
    movsd (%rsi,%rbx), %xmm11  # L[i][i]
    divsd %xmm11, %xmm6

    # Store L[j][i]
    movq %r15, %rax
    movsd %xmm6, (%rsi,%rax,8)

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    cmpq %r11, %r8
    jl .Li_loop

    xorl %eax, %eax           # return 0
    jmp .Lepilogue

.Lnot_pos_def:
    # return k+1 where k = current i (the failing diagonal)
    movq %r8, %rax
    incq %rax
    jmp .Lepilogue

.Lret0:
    xorl %eax, %eax

.Lepilogue:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
