.globl cholesky
cholesky:
    # rdi = n, rsi = A
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # A base pointer
    xor %r14, %r14          # k = 0
    lea (%rdi,%rdi,2), %rax
    shl $3, %rax
    mov %rax, %r15          # stride = 8 * 3n  (not used directly; we'll compute each row offset)

    # Outer loop over k from 0 to n-1
    xor %r14, %r14          # k = 0
.Louter:
    cmp %r12, %r14
    jge .Ldone

    # Compute index of A[k*n + k] = k*(n+1)
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rbx  # &A[k][k]

    # Load diagonal value (before overwrite)
    movsd (%rbx), %xmm0
    # Check positive: if <= 0 return k+1
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lnotpos

    # Compute sqrt(diag)
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbx)      # store L[k][k]

    # For i = k+1 .. n-1:
    mov %r14, %rax
    add $1, %rax
    cmp %r12, %rax
    jge .Lnextk

    # Loop i
    mov %rax, %rbp           # i = k+1
.Louter_i:
    cmp %r12, %rbp
    jge .Lnextk

    # Compute index A[i*n + k]
    mov %rbp, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rbx  # &A[i][k]

    # Load A[i][k]
    movsd (%rbx), %xmm1
    # For j = 0 .. k-1:
    xor %r11, %r11           # j=0
    xorpd %xmm2, %xmm2       # sum=0.0
.Linner_j:
    cmp %r14, %r11
    jge .Lafter_j

    # A[i][j] = at row i, col j
    mov %rbp, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm3

    # A[k][j] = at row k, col j
    mov %r14, %rax
    imul %r12, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm4

    # sum += A[i][j] * A[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %r11
    jmp .Linner_j
.Lafter_j:
    # A[i][k] = (A[i][k] - sum) / A[k][k]
    subsd %xmm2, %xmm1
    # load diag value
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    lea (%r13,%rax,8), %rdx
    movsd (%rdx), %xmm5
    divsd %xmm5, %xmm1
    movsd %xmm1, (%rbx)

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
