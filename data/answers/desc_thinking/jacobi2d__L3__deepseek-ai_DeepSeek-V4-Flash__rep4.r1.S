    .text
    .globl jacobi2d
    .type jacobi2d, @function

// void jacobi2d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r12          // tsteps
    mov     %rsi, %r13          // n
    mov     %rdx, %r14          // A
    mov     %rcx, %r15          // B

    // Precompute 8*n (bytes per row)
    lea     (%r13,%r13,8), %r10 // 8*n

    // Constant 0.2
    movsd   .Lc02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    // Main loop over tsteps
.Ltstep_loop:
    // First phase: B = 0.2 * (A[i-1][j] + A[i][j-1] + A[i][j] + A[i][j+1] + A[i+1][j])
    // Process interior rows i = 1 to n-2
    mov     $1, %r8             // i

.Lrow_loop_B:
    // Compute pointers for row i
    // Base pointers for A rows: A[i-1], A[i], A[i+1]
    lea     (%r14,%r8,8), %rax  // A + i*8 (for row i)
    sub     %r10, %rax          // A[i-1] pointer
    mov     %rax, %r9           // save A[i-1]
    add     %r10, %rax          // A[i]
    mov     %rax, %r11          // save A[i]
    add     %r10, %rax          // A[i+1]

    // B[i] pointer
    lea     (%r15,%r8,8), %rbx  // B + i*8

    // Inner loop over columns j = 1 to n-2
    mov     $1, %rdx            // j

.Lcol_loop_B:
    // Load A[i-1][j]
    movsd   (%r9,%rdx,8), %xmm0
    // Load A[i+1][j]
    addsd   (%rax,%rdx,8), %xmm0
    // Load A[i][j-1]
    movsd   -8(%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Load A[i][j]
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Load A[i][j+1]
    movsd   8(%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Multiply by 0.2
    mulsd   %xmm15, %xmm0
    // Store to B[i][j]
    movsd   %xmm0, (%rbx,%rdx,8)

    inc     %rdx
    lea     -1(%r13), %rcx      // n-1
    cmp     %rdx, %rcx
    jg      .Lcol_loop_B

    // Next row
    inc     %r8
    lea     -2(%r13), %rcx      // n-2
    cmp     %r8, %rcx
    jl      .Lrow_loop_B

    // Second phase: A = 0.2 * (B[i-1][j] + B[i][j-1] + B[i][j] + B[i][j+1] + B[i+1][j])
    // Process interior rows i = 1 to n-2
    mov     $1, %r8             // i

.Lrow_loop_A:
    // Compute pointers for row i
    // Base pointers for B rows: B[i-1], B[i], B[i+1]
    lea     (%r15,%r8,8), %rax  // B + i*8 (for row i)
    sub     %r10, %rax          // B[i-1] pointer
    mov     %rax, %r9           // save B[i-1]
    add     %r10, %rax          // B[i]
    mov     %rax, %r11          // save B[i]
    add     %r10, %rax          // B[i+1]

    // A[i] pointer
    lea     (%r14,%r8,8), %rbx  // A + i*8

    // Inner loop over columns j = 1 to n-2
    mov     $1, %rdx            // j

.Lcol_loop_A:
    // Load B[i-1][j]
    movsd   (%r9,%rdx,8), %xmm0
    // Load B[i+1][j]
    addsd   (%rax,%rdx,8), %xmm0
    // Load B[i][j-1]
    movsd   -8(%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Load B[i][j]
    movsd   (%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Load B[i][j+1]
    movsd   8(%r11,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0
    // Multiply by 0.2
    mulsd   %xmm15, %xmm0
    // Store to A[i][j]
    movsd   %xmm0, (%rbx,%rdx,8)

    inc     %rdx
    lea     -1(%r13), %rcx      // n-1
    cmp     %rdx, %rcx
    jg      .Lcol_loop_A

    // Next row
    inc     %r8
    lea     -2(%r13), %rcx      // n-2
    cmp     %r8, %rcx
    jl      .Lrow_loop_A

    // Decrement tsteps and loop
    dec     %r12
    jnz     .Ltstep_loop

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.align 8
.Lc02: .double 0.2
.size jacobi2d, .-jacobi2d
