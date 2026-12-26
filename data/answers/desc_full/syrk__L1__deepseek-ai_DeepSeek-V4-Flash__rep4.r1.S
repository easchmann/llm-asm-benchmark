    .text
    .globl syrk
    .type syrk, @function

// void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
// rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r12          // n
    mov     %rsi, %r13          // m
    mov     %rdx, %r14          // C
    mov     %rcx, %r15          // A

    // Broadcast alpha and beta to all lanes
    vbroadcastsd %xmm0, %ymm10   // ymm10 = alpha
    vbroadcastsd %xmm1, %ymm11   // ymm11 = beta

    // Main loop over rows i
    xor     %rbx, %rbx          // i = 0
.row_loop:
    cmp     %r12, %rbx
    jge     .done

    // For each column j <= i
    xor     %r9, %r9            // j = 0
.col_loop:
    cmp     %rbx, %r9
    jg      .next_row

    // Compute row offsets
    imul    %r13, %rbx, %r10    // i * m
    lea     (%r15,%r10,8), %r11 // &A[i][0]
    imul    %r13, %r9, %r10     // j * m
    lea     (%r15,%r10,8), %rax // &A[j][0]

    // Compute C offset: i*n + j
    imul    %r12, %rbx, %r10    // i * n
    add     %r9, %r10           // i*n + j
    lea     (%r14,%r10,8), %rdx // &C[i][j]

    // Initialize accumulator ymm12 = 0
    vxorpd  %ymm12, %ymm12, %ymm12

    // Vectorized dot product over m elements (process 8 per iteration)
    xor     %r10, %r10          // k = 0
    mov     %r13, %r8
    and     $-8, %r8            // r8 = m rounded down to multiple of 8

.dot_loop:
    cmp     %r8, %r10
    jge     .dot_remaining

    vmovupd (%r11,%r10,8), %ymm0     // A[i][k..k+7]
    vmovupd (%rax,%r10,8), %ymm1     // A[j][k..k+7]
    vmulpd  %ymm1, %ymm0, %ymm2     // element-wise multiplication
    vaddpd  %ymm2, %ymm12, %ymm12   // accumulate

    add     $8, %r10
    jmp     .dot_loop

.dot_remaining:
    // Handle remaining elements (0-7)
    mov     %r13, %r8
    and     $7, %r8              // remainder = m mod 8
    xor     %r10, %r10

.rem_loop:
    cmp     %r8, %r10
    jge     .dot_done

    vmovsd  (%r11,%r10,8), %xmm0
    vmovsd  (%rax,%r10,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm12, %xmm12

    inc     %r10
    jmp     .rem_loop

.dot_done:
    // ymm12 contains the sum (lower double has the sum)
    // Compute C[i][j] = beta*C[i][j] + alpha*sum
    vmovsd  (%rdx), %xmm2       // C[i][j]
    vfmadd231sd %xmm11, %xmm2, %xmm12  // ymm12 = alpha*sum + beta*C
    vmovsd  %xmm12, (%rdx)      // store result

    inc     %r9
    jmp     .col_loop

.next_row:
    inc     %rbx
    jmp     .row_loop

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size syrk, .-syrk
