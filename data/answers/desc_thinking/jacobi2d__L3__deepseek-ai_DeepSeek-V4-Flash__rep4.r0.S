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

    // Constants
    mov     $1, %rax
    mov     $2, %rbx
    lea     -2(%r13), %rcx      // inner_size = n-2

    // We'll loop over tsteps
    mov     %r12, %r11
    test    %r11, %r11
    jle     .done

    // Precompute some offsets
    lea     (%r13,%r13,8), %r10 // 8*n (bytes per row)
    lea     (%r13,%r13,8), %r9  // 8*n

    // Main loop over tsteps
.Ltstep_loop:
    // B = 0.2 * (A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1] + A[i][j])
    // size of inner columns = n-2, but we can process 4 doubles per iteration with AVX2
    // We'll process 4 columns at a time, handling the rest scalar if needed

    // For each row i from 1 to n-2:
    mov     $1, %r8             // i index
    lea     (%r14,%r8,8), %rax  // ptr to A[i-1][0]
    sub     $8, %rax            // A[i-1][-1] (will add offsets later)
    lea     (%r14,%r8,8), %rbx  // ptr to A[i][0]
    lea     (%r14,%r8,8), %rcx  // ptr to A[i+1][0]
    add     %r9, %rcx

.row_loop_B:
    // Interior columns j from 1 to n-2
    mov     $1, %rdx            // j index
    // Vector pointer for this row
    lea     (%rax,%rdx,8), %rsi // ptr to A[i-1][j]
    lea     (%rbx,%rdx,8), %rdi // ptr to A[i][j]
    lea     (%rcx,%rdx,8), %rbp // ptr to A[i+1][j]

    // Process 4 columns at a time if possible
    mov     %rcx, %r10          // save inner columns count
    lea     -1(%r13), %r10      // columns 1..n-2 => n-2 columns
    mov     %r10, %r9
    sub     $1, %r9             // n-3

    // vector loop
    xor     %r11, %r11
    lea     -3(%r9), %r11       // (n-3)-3 = n-6, max vector iterations
    test    %r11, %r11
    jle     .scalar_loop_B

    // Precompute 0.2 constant
    movsd   .Lc02(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15   // all 0.2

.vector_loop_B:
    // Load A[i-1][j..j+3]
    vmovupd (%rsi), %ymm0
    // Load A[i+1][j..j+3]
    vmovupd (%rbp), %ymm1
    // Load A[i][j-1]..A[i][j+2] (shifted by -1)
    vmovupd -8(%rdi), %ymm2
    // Load A[i][j]..A[i][j+3]
    vmovupd (%rdi), %ymm3
    // Load A[i][j+1]..A[i][j+4] (shifted by +1)
    vmovupd 8(%rdi), %ymm4

    // Sum: ymm0 = A[i-1][j] 
    //       ymm1 = A[i+1][j]
    //       ymm2 = A[i][j-1]
    //       ymm3 = A[i][j]
    //       ymm4 = A[i][j+1]
    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5

    // Store to B[i][j..j+3]
    lea     (%r15,%rdx,8), %rax2
    // Actually need to compute B pointer: B + i*n + j
    // We have r15 = B, i in r8, n in r13, j in rdx
    mov     %r15, %rbx2         // temporary
    imul    %r13, %r8, %rax3    // i*n
    add     %rax3, %rbx2        // B + i*n
    add     %rdx, %rbx2         // + j (in doubles, so times 8)
    shl     $3, %rbx2
    vmovupd %ymm5, (%rbx2)

    // Advance pointers
    add     $32, %rsi
    add     $32, %rbp
    add     $32, %rdi
    add     $4, %rdx            // j += 4
    dec     %r11
    jnz     .vector_loop_B

    // Remaining scalar columns (0-3)
.scalar_loop_B:
    // While j < n-1 (since we stop at n-2)
    lea     -1(%r13), %r10      // n-1
    cmp     %rdx, %r10
    jle     .row_done_B

.scalar_inner_B:
    // Compute B[i][j] = 0.2*(A[i-1][j]+A[i+1][j]+A[i][j-1]+A[i][j]+A[i][j+1])
    lea     (%rsi,%rdx,8), %rax1
    movsd   (%rax1), %xmm0       // A[i-1][j]
    lea     (%rbp,%rdx,8), %rax2
    addsd   (%rax2), %xmm0       // + A[i+1][j]
    lea     (%rdi,%rdx,8), %rax3
    movsd   -8(%rax3), %xmm1     // A[i][j-1]
    addsd   (%rax3), %xmm0       // + A[i][j]
    addsd   8(%rax3), %xmm0      // + A[i][j+1]
    addsd   %xmm1, %xmm0
    mulsd   .Lc02(%rip), %xmm0

    // Store to B[i][j]
    lea     (%r15,%r8,8), %rbx
    imul    %r13, %r8, %rax
    add     %rax, %rbx
    add     %rdx, %rbx
    shl     $3, %rbx
    movsd   %xmm0, (%rbx)

    inc     %rdx
    lea     -1(%r13), %r10
    cmp     %rdx, %r10
    jg      .scalar_inner_B

.row_done_B:
    inc     %r8
    lea     -2(%r13), %r10
    cmp     %r8, %r10
    jl      .row_loop_B

    // Now do the same from B back to A
    // Swap A and B for the second half
    xchg    %r14, %r15

    // Repeat the same loop, but now source is B, dest is A
    // We'll just reuse the code by swapping pointers and jumping

    // But careful: we need to restore rsi/rdi/rbp for the row loop
    // We'll just repeat the same structure

    // For each row i from 1 to n-2:
    mov     $1, %r8             // i index
    lea     (%r15,%r8,8), %rax  // ptr to B[i-1][0]
    sub     $8, %rax
    lea     (%r15,%r8,8), %rbx  // ptr to B[i][0]
    lea     (%r15,%r8,8), %rcx  // ptr to B[i+1][0]
    add     %r9, %rcx           // r9 still holds 8*n

.row_loop_A:
    mov     $1, %rdx
    lea     (%rax,%rdx,8), %rsi // B[i-1][j]
    lea     (%rbx,%rdx,8), %rdi // B[i][j]
    lea     (%rcx,%rdx,8), %rbp // B[i+1][j]

    // Use same vector loop logic, but store to A
    mov     %rcx, %r10
    lea     -1(%r13), %r10
    mov     %r10, %r9
    sub     $1, %r9

    xor     %r11, %r11
    lea     -3(%r9), %r11
    test    %r11, %r11
    jle     .scalar_loop_A

    vbroadcastsd .Lc02(%rip), %ymm15

.vector_loop_A:
    vmovupd (%rsi), %ymm0
    vmovupd (%rbp), %ymm1
    vmovupd -8(%rdi), %ymm2
    vmovupd (%rdi), %ymm3
    vmovupd 8(%rdi), %ymm4

    vaddpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm2, %ymm3, %ymm6
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5

    // Store to A[i][j..j+3]
    lea     (%r14,%r8,8), %rbx2
    imul    %r13, %r8, %rax3
    add     %rax3, %rbx2
    add     %rdx, %rbx2
    shl     $3, %rbx2
    vmovupd %ymm5, (%rbx2)

    add     $32, %rsi
    add     $32, %rbp
    add     $32, %rdi
    add     $4, %rdx
    dec     %r11
    jnz     .vector_loop_A

.scalar_loop_A:
    lea     -1(%r13), %r10
    cmp     %rdx, %r10
    jle     .row_done_A

.scalar_inner_A:
    lea     (%rsi,%rdx,8), %rax1
    movsd   (%rax1), %xmm0
    lea     (%rbp,%rdx,8), %rax2
    addsd   (%rax2), %xmm0
    lea     (%rdi,%rdx,8), %rax3
    movsd   -8(%rax3), %xmm1
    addsd   (%rax3), %xmm0
    addsd   8(%rax3), %xmm0
    addsd   %xmm1, %xmm0
    mulsd   .Lc02(%rip), %xmm0

    lea     (%r14,%r8,8), %rbx
    imul    %r13, %r8, %rax
    add     %rax, %rbx
    add     %rdx, %rbx
    shl     $3, %rbx
    movsd   %xmm0, (%rbx)

    inc     %rdx
    lea     -1(%r13), %r10
    cmp     %rdx, %r10
    jg      .scalar_inner_A

.row_done_A:
    inc     %r8
    lea     -2(%r13), %r10
    cmp     %r8, %r10
    jl      .row_loop_A

    // Swap back for next iteration
    xchg    %r14, %r15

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
