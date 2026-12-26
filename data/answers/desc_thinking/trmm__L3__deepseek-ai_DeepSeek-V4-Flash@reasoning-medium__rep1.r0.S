.globl trmm

.text

/* 
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * Compute B = alpha * A^T * B.
 * A is m x m unit lower triangular (only entries below diagonal are stored and used).
 * B is m x n, stored row-major, overwritten with result.
 */
 
trmm:
    // Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load arguments
    movq    %rdi, %r12          // m
    movq    %rsi, %r13          // n
    movq    %rdx, %r14          // A
    movq    %rcx, %r15          // B

    // Broadcast alpha to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0   // ymm0 = [alpha, alpha, alpha, alpha]

    // Compute strides in bytes
    leaq    (%r13,%r13,8), %r9  // r9 = n * 8        (stride for B rows)
    leaq    (%r12,%r12,8), %r10 // r10 = m * 8       (stride for A rows)

    // Vector loop limit: j <= n - 4
    movq    %r13, %rbp
    subq    $4, %rbp            // rbp = n - 4

    // Outer loop over rows i = 0 .. m-1
    xorl    %ebx, %ebx          // i = 0
.L_outer_loop:
    cmpq    %r12, %rbx
    jge     .L_done

    // r11 = &B[i][0] = B + i*n*8
    movq    %rbx, %rax
    imulq   %r13, %rax          // i * n
    leaq    (%r15,%rax,8), %r11

    // Vector loop over columns j = 0, 4, 8, ...
    xorl    %r8d, %r8d          // j = 0
    cmpq    $0, %rbp
    jl      .L_scalar_loop      // if n < 4, skip vector loop

.L_vector_loop:
    cmpq    %rbp, %r8
    jg      .L_scalar_loop      // if j > n-4, exit vector loop

    // rdx = &B[i][j]
    leaq    (%r11,%r8,8), %rdx

    // Load current B[i][j..j+3] as accumulator
    vmovupd (%rdx), %ymm1

    // Set up A_ptr and B_ptr for inner k loop (k from i+1 to m-1)
    // A_ptr = A + ((i+1)*m + i)*8
    leaq    1(%rbx), %rax       // i+1
    imulq   %r12, %rax          // (i+1)*m
    addq    %rbx, %rax          // (i+1)*m + i
    leaq    (%r14,%rax,8), %rsi // A_ptr

    // B_ptr = B + ((i+1)*n + j)*8
    leaq    1(%rbx), %rax       // i+1
    imulq   %r13, %rax          // (i+1)*n
    addq    %r8, %rax           // (i+1)*n + j
    leaq    (%r15,%rax,8), %rdi // B_ptr

    // Inner k count = m - i - 1
    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    testq   %rcx, %rcx
    jle     .L_vector_scale     // if count <= 0, skip inner loop

.L_vector_inner:
    // Load a = A[k][i]
    vmovsd  (%rsi), %xmm3
    vbroadcastsd %xmm3, %ymm3   // broadcast a to 4 lanes

    // Load B[k][j..j+3]
    vmovupd (%rdi), %ymm2

    // acc += a * b
    vfmadd231pd %ymm3, %ymm2, %ymm1

    // Advance pointers
    addq    %r10, %rsi          // A_ptr += m*8
    addq    %r9, %rdi           // B_ptr += n*8
    decq    %rcx
    jnz     .L_vector_inner

.L_vector_scale:
    // scale by alpha and store
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $4, %r8             // j += 4
    jmp     .L_vector_loop

.L_scalar_loop:
    // Scalar tail: handle remaining columns j .. n-1
    cmpq    %r13, %r8
    jge     .L_next_i

    // rdx = &B[i][j]
    leaq    (%r11,%r8,8), %rdx

    // scalar accumulator = B[i][j]
    vmovsd  (%rdx), %xmm1

    // Set up A_ptr and B_ptr for inner k loop
    leaq    1(%rbx), %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rsi

    leaq    1(%rbx), %rax
    imulq   %r13, %rax
    addq    %r8, %rax
    leaq    (%r15,%rax,8), %rdi

    movq    %r12, %rcx
    subq    %rbx, %rcx
    subq    $1, %rcx
    testq   %rcx, %rcx
    jle     .L_scalar_scale

.L_scalar_inner:
    vmovsd  (%rsi), %xmm2       // a = A[k][i]
    vmovsd  (%rdi), %xmm3       // b = B[k][j]
    vfmadd231sd %xmm2, %xmm3, %xmm1  // acc += a*b
    addq    %r10, %rsi
    addq    %r9, %rdi
    decq    %rcx
    jnz     .L_scalar_inner

.L_scalar_scale:
    // scale by alpha (alpha is in xmm0)
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    incq    %r8
    jmp     .L_scalar_loop

.L_next_i:
    incq    %rbx
    jmp     .L_outer_loop

.L_done:
    // Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
