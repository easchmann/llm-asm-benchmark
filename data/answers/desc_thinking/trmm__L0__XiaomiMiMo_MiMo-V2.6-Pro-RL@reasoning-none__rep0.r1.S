    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    // System V arguments: 
    // rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save input arguments
    movq    %rdi, %r12          // r12 = m
    movq    %rsi, %r13          // r13 = n
    movq    %rdx, %r15          // r15 = A
    movq    %rcx, %r14          // r14 = B (Base pointer for B)

    // Calculate strides in bytes
    leaq    (%r12, %r12), %r8
    shlq    $3, %r8             // r8 = m * 8 (Row stride of A)
    leaq    (%r13, %r13), %rsi
    shlq    $3, %rsi            // rsi = n * 8 (Row stride of B)

    // Outer loop
    movq    $0, %rbx            // rbx = i
    
.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_done

    // j loop
    movq    $0, %r9             // r9 = j
    
.L_j_loop:
    cmpq    %r13, %r9
    jge     .L_j_done

    // Inner k loop setup
    vpxor   %xmm1, %xmm1, %xmm1 // Accumulator = 0.0
    
    leaq    1(%rbx), %r10       // r10 = i + 1
    cmpl    %r12d, %r10d
    jge     .L_k_done

    imulq   %r8, %r10           // r10 = (i + 1) * A_row_stride
    leaq    (%r15, %r10), %r10  // r10 = A + ...
    leaq    (%r10, %rbx, 8), %r10 // r10 = &A[i+1][i]

    leaq    1(%rbx), %rdx       // rdx = i + 1
    imulq   %rsi, %rdx          // rdx = (i + 1) * B_row_stride
    leaq    (%r14, %rdx), %rdx  // rdx = B + ...
    leaq    (%rdx, %r9, 8), %rdx // rdx = &B[i+1][j]

    movq    %r12, %rcx
    subq    %rbx, %rcx          // rcx = m - i (Outer limit)
    decq    %rcx                // rcx = m - i - 1 (Loop count)

.L_k_loop:
    vmovsd  (%r10), %xmm2       // Load A[k][i]
    vmovsd  (%rdx), %xmm3       // Load B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm2 // A * B
    vaddsd  %xmm2, %xmm1, %xmm1 // Accumulate
    
    addq    %r8, %r10           // Next row in A
    addq    %rsi, %rdx          // Next row in B
    
    decq    %rcx
    jne     .L_k_loop

.L_k_done:
    // Calculate &B[i][j] to store result
    movq    %rbx, %rax
    imulq   %rsi, %rax          // rax = i * B_row_stride
    addq    %r14, %rax          // rax = &B[i][0]
    leaq    (%rax, %r9, 8), %rax // rax = &B[i][j]

    vmulsd  %xmm0, %xmm1, %xmm1 // Multiply by alpha
    vmovsd  %xmm1, (%rax)       // Store result

    incq    %r9                 // j++
    jmp     .L_j_loop

.L_j_done:
    incq    %rbx                // i++
    jmp     .L_i_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm
