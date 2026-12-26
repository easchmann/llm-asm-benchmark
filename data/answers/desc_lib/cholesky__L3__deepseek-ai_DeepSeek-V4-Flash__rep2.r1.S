.globl cholesky
cholesky:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # A base pointer
    xor %r14, %r14          # k = 0

.Louter:
    cmp %r12, %r14
    jge .Ldone

    # Compute sum = Σ_{j=0}^{k-1} A[k][j]² 
    xor %r11, %r11          # j=0
    xorpd %xmm2, %xmm2      # sum = 0.0
    test %r14, %r14
    jz .Lno_sum_for_diag
.Linner_sum_diag:
    cmp %r14, %r11
    jge .Lno_sum_for_diag
    # A[k][j] index = k*n + j
    mov %r14, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    inc %r11
    jmp .Linner_sum_diag
.Lno_sum_for_diag:
    # Load diagonal A[k][k]
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rbx
    movsd (%rbx), %xmm0
    subsd %xmm2, %xmm0
    # Check positive
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lnotpos
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbx)     # store L[k][k]

    # Compute for rows i = k+1 .. n-1
    mov %r14, %rax
    add $1, %rax
    cmp %r12, %rax
    jge .Lnextk

    mov %rax, %rbp          # i = k+1
.Louter_i:
    cmp %r12, %rbp
    jge .Lnextk

    # Compute index A[i][k] = i*n + k
    mov %rbp, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rcx

    # Load A[i][k] (current value)
    movsd (%rcx), %xmm1
    # Compute sum = Σ_{j=0}^{k-1} A[i][j]·A[k][j]
    xor %r11, %r11
    xorpd %xmm2, %xmm2
    test %r14, %r14
    jz .Lno_sum_for_row
.Linner_row:
    cmp %r14, %r11
    jge .Lno_sum_for_row
    # A[i][j] = i*n + j
    mov %rbp, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm3
    # A[k][j] = k*n + j
    mov %r14, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %r11
    jmp .Linner_row
.Lno_sum_for_row:
    # A[i][k] = (A[i][k] - sum) / A[k][k]
    subsd %xmm2, %xmm1
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm5
    divsd %xmm5, %xmm1
    movsd %xmm1, (%rcx)

    inc %rbp
    jmp .Louter_i

.Lnextk:
    inc %r14
    jmp .Louter

.Lnotpos:
    mov %r14, %rax
    inc %rax
    jmp .Lreturn

.Ldone:
    xor %rax, %rax

.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
