.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    # Save callee-saved registers and align stack
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp          # align to 16 bytes

    # Load m, n, alpha into registers
    mov  %rdi, %r10         # r10 = m
    mov  %rsi, %r11         # r11 = n
    movsd %xmm0, %xmm5      # xmm5 = alpha

    # Loop over rows i from 0 to m-1
    xor  %r12, %r12         # i = 0

.Lrow_loop:
    cmp  %r10, %r12
    jge  .Ldone

    # For each column j from 0 to n-1
    xor  %r13, %r13         # j = 0

.Lcol_loop:
    cmp  %r11, %r13
    jge  .Lnext_row

    # Compute B[i][j]  = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    
    # Load B[i][j] into xmm1
    mov  %r12, %rax         # rax = i
    imul %r11, %rax         # rax = i*n
    add  %r13, %rax         # rax = i*n + j
    lea  (%rcx,%rax,8), %rax # address of B[i][j]
    movsd (%rax), %xmm1     # xmm1 = B[i][j]

    # Sum = 0.0 (in xmm2)
    xorpd %xmm2, %xmm2

    # k loop from i+1 to m-1
    mov  %r12, %r14         # r14 = k
    add  $1, %r14           # k = i+1
    cmp  %r10, %r14
    jge  .Lskip_sum

.Lk_loop:
    # Load A[k][i] (column i of row k)      A is unit lower triangular so A[k* m + i] where i < k
    mov  %r14, %rax         # rax = k
    imul %r10, %rax         # rax = k*m
    add  %r12, %rax         # rax = k*m + i
    lea  (%rdx,%rax,8), %rax # &A[k][i]
    movsd (%rax), %xmm3     # xmm3 = A[k][i]

    # Load B[k][j]
    mov  %r14, %rax         # rax = k
    imul %r11, %rax         # rax = k*n
    add  %r13, %rax         # rax = k*n + j
    lea  (%rcx,%rax,8), %rax # &B[k][j]
    movsd (%rax), %xmm4     # xmm4 = B[k][j]

    # sum += A[k][i] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2      # xmm2 = sum

    inc  %r14
    cmp  %r10, %r14
    jl   .Lk_loop

.Lskip_sum:
    # sum += B[i][j] 
    addsd %xmm1, %xmm2

    # multiply by alpha
    mulsd %xmm5, %xmm2

    # store result into B[i][j]
    mov  %r12, %rax
    imul %r11, %rax
    add  %r13, %rax
    lea  (%rcx,%rax,8), %rax
    movsd %xmm2, (%rax)

    inc  %r13
    jmp  .Lcol_loop

.Lnext_row:
    inc  %r12
    jmp  .Lrow_loop

.Ldone:
    # restore stack and registers
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
