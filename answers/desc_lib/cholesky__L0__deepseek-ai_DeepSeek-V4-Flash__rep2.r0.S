.text
.globl cholesky
.type cholesky, @function

cholesky:
    // Arguments:
    // rdi = n (long)
    // rsi = A (double*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    // Keep n in rbx, A in rsi (already there)
    mov %rdi, %rbx
    
    // j loop: j from 0 to n-1
    xor %r12, %r12          // r12 = j (outer loop counter)
    
.Lj_loop:
    cmp %rbx, %r12
    jge .Lreturn_zero
    
    // Compute A[j*n + j] address: rsi + (j*n + j)*8
    mov %r12, %rax          // rax = j
    imul %rbx, %rax         // rax = j*n
    add %r12, %rax          // rax = j*n + j
    shl $3, %rax            // *8 bytes
    lea (%rsi,%rax), %r13   // r13 = &A[j*n + j]
    
    // d = A[j*n + j]
    movsd (%r13), %xmm0
    
    // k loop: for k = 0 to j-1
    xor %r14, %r14          // r14 = k
    test %r12, %r12
    jz .Lafter_k_loop
    
.Lk_loop:
    // Compute A[j*n + k] address: rsi + (j*n + k)*8
    mov %r12, %rax
    imul %rbx, %rax
    add %r14, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r15   // r15 = &A[j*n + k]
    
    // d -= A[j*n + k] * A[j*n + k]
    movsd (%r15), %xmm1
    mulsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    
    inc %r14
    cmp %r12, %r14
    jl .Lk_loop
    
.Lafter_k_loop:
    // Check if d > 0.0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    jae .Lreturn_jplus1    // if d <= 0 (not > 0), return j+1
    
    // d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    // A[j*n + j] = d
    movsd %xmm0, (%r13)
    
    // i loop: for i = j+1 to n-1
    mov %r12, %rax
    inc %rax
    mov %rax, %r15          // i = j+1
    
.Li_loop:
    cmp %rbx, %r15
    jge .Lnext_j
    
    // Compute A[i*n + j] address: rsi + (i*n + j)*8
    mov %r15, %rax
    imul %rbx, %rax
    add %r12, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r13   // r13 = &A[i*n + j]
    
    // s = A[i*n + j]
    movsd (%r13), %xmm2     // xmm2 = s
    
    // k loop: for k = 0 to j-1
    xor %r14, %r14
    test %r12, %r12
    jz .Lafter_ik_loop
    
.Lik_loop:
    // A[i*n + k] address
    mov %r15, %rax
    imul %rbx, %rax
    add %r14, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r8    // r8 = &A[i*n + k]
    
    // A[j*n + k] address
    mov %r12, %rax
    imul %rbx, %rax
    add %r14, %rax
    shl $3, %rax
    lea (%rsi,%rax), %r9    // r9 = &A[j*n + k]
    
    // s -= A[i*n + k] * A[j*n + k]
    movsd (%r8), %xmm3
    movsd (%r9), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %r14
    cmp %r12, %r14
    jl .Lik_loop
    
.Lafter_ik_loop:
    // A[i*n + j] = s / d
    divsd %xmm0, %xmm2
    movsd %xmm2, (%r13)
    
    inc %r15
    jmp .Li_loop
    
.Lnext_j:
    inc %r12
    jmp .Lj_loop
    
.Lreturn_jplus1:
    mov %r12, %rax
    inc %rax
    jmp .Lepilogue
    
.Lreturn_zero:
    xor %eax, %eax
    
.Lepilogue:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size cholesky, .-cholesky
