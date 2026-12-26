    .text
    .globl cholesky
cholesky:
    // Arguments: rdi = n, rsi = A
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          // align stack

    mov    %rdi, %rbp        // n
    mov    %rsi, %rbx        // A base pointer

    xor    %r15d, %r15d      // k = 0

outer_loop:
    cmp    %rbp, %r15        // if (k >= n) done
    jge    done_success

    // Compute diagonal element A[k][k]
    mov    %r15, %rcx        // k
    imul   %rbp, %rcx        // k*n
    lea    (%rbx,%rcx,8), %r14   // &A[k*n + k]

    // Compute sum_{j=0}^{k-1} L[k][j]^2
    vxorpd %xmm0, %xmm0, %xmm0   // sum = 0
    xor    %r8d, %r8d             // j = 0
    test   %r15, %r15
    jz     diagonal_done          // if k == 0, no inner sum

j_loop:
    // L[k][j] = A[k*n + j]
    mov    %r15, %rax
    imul   %rbp, %rax
    add    %r8, %rax
    lea    (%rbx,%rax,8), %rdx     // &A[k*n + j]
    vmovsd (%rdx), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3     // L[k][j]^2
    vaddsd %xmm3, %xmm0, %xmm0     // sum += ...
    inc    %r8
    cmp    %r15, %r8
    jl     j_loop

diagonal_done:
    // diag = A[k][k] - sum
    vmovsd 0(%r14), %xmm2          // diag = A[k][k]
    vsubsd %xmm0, %xmm2, %xmm2     // diag -= sum
    
    // Check positive definiteness: diag > 0
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm2          // compare diag with 0
    jbe    not_positive_definite   // if diag <= 0, not positive definite

    vsqrtsd %xmm2, %xmm2, %xmm2    // diag = sqrt(diag)
    vmovsd %xmm2, 0(%r14)          // A[k][k] = sqrt(diag)

    // If k == n-1, done
    mov    %r15, %rax
    inc    %rax
    cmp    %rbp, %rax
    jge    done_success

    // Compute L[i][k] for i = k+1..n-1
    mov    %r15, %r13              // k
    inc    %r13                    // i = k+1

i_loop:
    // acc = A[i][k]
    mov    %r13, %rax
    imul   %rbp, %rax
    add    %r15, %rax
    lea    (%rbx,%rax,8), %r12     // &A[i*n + k]
    vmovsd (%r12), %xmm2           // acc = A[i][k]

    // sum over j=0..k-1 : L[i][j]*L[k][j]
    xor    %r8d, %r8d
    vxorpd %xmm3, %xmm3, %xmm3
    test   %r15, %r15
    jz     after_sum
ij_loop:
    // L[i][j] = A[i*n + j]
    mov    %r13, %rax
    imul   %rbp, %rax
    add    %r8, %rax
    lea    (%rbx,%rax,8), %rdx
    vmovsd (%rdx), %xmm4          // L[i][j]

    // L[k][j] = A[k*n + j]
    mov    %r15, %rax
    imul   %rbp, %rax
    add    %r8, %rax
    lea    (%rbx,%rax,8), %rcx
    vmovsd (%rcx), %xmm5          // L[k][j]

    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm3, %xmm3    // sum += L[i][j]*L[k][j]
    inc    %r8
    cmp    %r15, %r8
    jl     ij_loop

after_sum:
    vsubsd %xmm3, %xmm2, %xmm2    // A[i][k] -= sum
    // divide by L[k][k] (stored at A[k*n + k])
    mov    %r15, %rax
    imul   %rbp, %rax
    add    %r15, %rax
    lea    (%rbx,%rax,8), %rdx
    vmovsd (%rdx), %xmm0          // L[k][k]
    vdivsd %xmm0, %xmm2, %xmm2    // divide
    vmovsd %xmm2, (%r12)          // A[i][k] = computed

    inc    %r13
    cmp    %rbp, %r13
    jl     i_loop

    inc    %r15
    jmp    outer_loop

not_positive_definite:
    mov    %r15, %rax
    inc    %rax
    jmp    finish

done_success:
    xor    %eax, %eax

finish:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
