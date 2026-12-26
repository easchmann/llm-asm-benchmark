    .text
    .globl gesummv
    .type gesummv, @function

// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
// rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // We'll keep n in r10
    mov     %rdi, %r10

    // Broadcast alpha and beta to all lanes
    vbroadcastsd %xmm0, %ymm8      // ymm8 = [alpha, alpha, ...]
    vbroadcastsd %xmm1, %ymm9      // ymm9 = [beta, beta, ...]

    // Zero out y initially (output only, undefined before)
    xor     %eax, %eax
    vpxor   %ymm10, %ymm10, %ymm10 // zeros

    // Main loop over rows
    xor     %r11, %r11             // row index i = 0
.row_loop:
    cmp     %r10, %r11
    jge     .done

    // Compute row pointer for A: A + i*n*8
    imul    %r10, %r11             // r11 = i*n (temporarily)
    shl     $3, %r11               // *8 for bytes
    lea     (%rsi,%r11), %r12      // r12 = &A[i][0]
    lea     (%rdx,%r11), %r13      // r13 = &B[i][0]
    // Restore original i for later use
    xor     %r14, %r14
    sub     %r10, %r11             // r11 = 0, but we'll keep track differently

    // We'll need i for later, save it
    push    %r11                   // save i (original) on stack
    // r11 = i now
    pop     %r11

    // Process row i: compute tmp[i] and y[i]
    // Use vector accumulation for first 4 elements, scalar for remainder
    // tmp_acc in ymm11, y_acc in ymm12
    vpxor   %ymm11, %ymm11, %ymm11
    vpxor   %ymm12, %ymm12, %ymm12

    xor     %r13d, %r13d           // column index j = 0
    mov     %r10, %r14             // n for column loop
    // Check if we can do 4 at a time (assuming n >= 1, but do general)
    mov     %r14, %rax
    and     $3, %eax               // remainder mod 4
    cmp     $0, %eax
    je      .vector_loop

    // Scalar remainder loop
.scalar_loop:
    movsd   (%r12,%r13,8), %xmm0   // A[i][j]
    movsd   (%r8,%r13,8), %xmm1    // x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm11          // tmp_acc[0] += A[i][j]*x[j]

    movsd   (%r13,%r8,8), %xmm0    // B[i][j] (restore if needed)
    // Actually need B pointer: r13 is B row pointer, but we overwrote it! 
    // We need to save B pointer separately - let's redo properly.
    
    // Rewrite scalar loop with correct pointers
    // We'll re-do from scratch with proper register usage

    // Restore original B pointer in r13
    // Let's rewind and properly implement

    // We'll restructure: keep A row in r12, B row in r13 that we saved earlier
    // But we had overwritten r13. Let's fix.

    // Actually, let's do a clean implementation:

    // After computing row pointer, it's easier to just do scalar or SIMD based on n

    // Let me redo from the start with clear register allocation

.align 16
// Clean implementation:
    // rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    // We'll use r10 = n, r11 = i, r12 = &A[i][0], r13 = &B[i][0], r14 = j

    // Prologue done, start:

    // Broadcast scalars
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    xor     %r11, %r11
.row_loop_clean:
    cmp     %r10, %r11
    jge     .done_clean

    // Compute row pointers
    mov     %r11, %rax
    imul    %r10, %rax
    shl     $3, %rax
    lea     (%rsi,%rax), %r12      // &A[i][0]
    lea     (%rdx,%rax), %r13      // &B[i][0]

    // Initialize accumulators
    vpxor   %ymm11, %ymm11, %ymm11 // tmp_acc
    vpxor   %ymm12, %ymm12, %ymm12 // y_acc

    xor     %r14, %r14             // j = 0
    // Process 4 elements at a time if possible
    mov     %r10, %rax
    shr     $2, %rax               // n/4
    test    %rax, %rax
    je      .scalar_loop_clean

    // Vector loop
.vector_loop_clean:
    vmovupd (%r12,%r14,8), %ymm0   // A[i][j..j+3]
    vmovupd (%r8,%r14,8), %ymm1    // x[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm11, %ymm11

    vmovupd (%r13,%r14,8), %ymm3   // B[i][j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm12, %ymm12

    add     $4, %r14
    dec     %rax
    jnz     .vector_loop_clean

    // Scalar remainder
.scalar_loop_clean:
    cmp     %r14, %r10
    jge     .finish_row_clean      // if j >= n, done

    movsd   (%r12,%r14,8), %xmm0   // A[i][j]
    movsd   (%r8,%r14,8), %xmm1    // x[j]
    mulsd   %xmm1, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11

    movsd   (%r13,%r14,8), %xmm2   // B[i][j]
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm12, %xmm12

    inc     %r14
    jmp     .scalar_loop_clean

.finish_row_clean:
    // Reduce ymm11 to scalar tmp_val
    vextractf128 $1, %ymm11, %xmm0  // get high 2 doubles
    vaddpd  %xmm0, %xmm11, %xmm0    // low + high
    vhaddpd %xmm0, %xmm0, %xmm0     // horizontal add
    // xmm0[0] = tmp[i]
    vmovsd  %xmm0, (%rcx,%r11,8)    // tmp[i] = tmp_val

    // Reduce ymm12 to scalar y_val
    vextractf128 $1, %ymm12, %xmm1
    vaddpd  %xmm1, %xmm12, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    // xmm1[0] = y_val (unscaled)

    // Now compute y[i] = alpha*tmp[i] + beta*y_val
    vmulsd  %xmm8, %xmm0, %xmm0    // alpha * tmp[i]
    vmulsd  %xmm9, %xmm1, %xmm1    // beta * y_val
    vaddsd  %xmm1, %xmm0, %xmm0    // final y[i]
    vmovsd  %xmm0, (%r9,%r11,8)    // y[i] = ...

    inc     %r11
    jmp     .row_loop_clean

.done_clean:
    // Epilogue
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gesummv, .-gesummv
