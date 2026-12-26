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

    // If m <= 8, just do scalar loop
    cmp     $8, %r13
    jle     .scalar_loop

    // Main vectorized loop over rows i
    xor     %rbx, %rbx          // i = 0
.Lrow_loop:
    cmp     %r12, %rbx
    jge     .done

    // For each column j <= i
    xor     %r9, %r9            // j = 0
.Lcol_loop:
    cmp     %rbx, %r9
    jg      .next_row

    // Compute row i of A: A[i][k] for k = 0..m-1
    mov     %r15, %rax          // base of A
    imul    %r13, %rbx, %r10    // r10 = i*m
    lea     (%rax,%r10,8), %r11 // &A[i][0]

    // Compute row j of A: A[j][k]
    imul    %r13, %r9, %r10     // r10 = j*m
    lea     (%rax,%r10,8), %rax  // &A[j][0]

    // Initialize accumulator ymm12 = 0
    vxorpd  %ymm12, %ymm12, %ymm12

    // Vectorized dot product over m elements
    xor     %r10, %r10          // k = 0
    mov     %r13, %r11
    and     $-8, %r11           // r11 = m rounded down to multiple of 8

.Ldot_loop:
    cmp     %r11, %r10
    jge     .dot_remaining

    vmovupd (%r11,%r10,8), %ymm0     // A[i][k..k+7]
    vmovupd (%rax,%r10,8), %ymm1     // A[j][k..k+7]
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm12, %ymm12

    add     $8, %r10
    jmp     .Ldot_loop

.dot_remaining:
    // Handle remaining elements (0-7)
    mov     %r13, %r11
    and     $7, %r11
    xor     %r10, %r10

.Lrem_loop:
    cmp     %r11, %r10
    jge     .dot_done

    vmovsd  (%r11,%r10,8), %xmm0
    vmovsd  (%rax,%r10,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm12, %xmm12

    inc     %r10
    jmp     .Lrem_loop

.dot_done:
    // Now compute C[i][j] = beta*C[i][j] + alpha*sum
    mov     %r14, %rdx
    imul    %r12, %rbx, %r10    // i*n
    add     %r9, %r10           // i*n + j
    lea     (%rdx,%r10,8), %rdx // &C[i][j]

    vmovsd  (%rdx), %xmm2       // C[i][j]
    vfmadd231sd %xmm11, %xmm2, %xmm12  // ymm12 = alpha*sum + beta*C
    vmovsd  %xmm12, (%rdx)      // store result

    inc     %r9
    jmp     .Lcol_loop

.next_row:
    inc     %rbx
    jmp     .Lrow_loop

.scalar_loop:
    // Simple scalar triple loop for small m
    xor     %rbx, %rbx          // i = 0
.Lscalar_i:
    cmp     %r12, %rbx
    jge     .done
    xor     %r9, %r9            // j = 0
.Lscalar_j:
    cmp     %rbx, %r9
    jg      .scalar_next_i

    // Compute sum
    mov     %r15, %rax
    imul    %r13, %rbx, %r10
    lea     (%rax,%r10,8), %r11  // &A[i][0]
    imul    %r13, %r9, %r10
    lea     (%rax,%r10,8), %rax  // &A[j][0]

    xorpd   %xmm12, %xmm12
    xor     %r10, %r10          // k = 0
.Lscalar_k:
    cmp     %r13, %r10
    jge     .scalar_done
    movsd   (%r11,%r10,8), %xmm0
    movsd   (%rax,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm12
    inc     %r10
    jmp     .Lscalar_k

.scalar_done:
    mov     %r14, %rdx
    imul    %r12, %rbx, %r10
    add     %r9, %r10
    lea     (%rdx,%r10,8), %rdx
    movsd   (%rdx), %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm10, %xmm12
    addsd   %xmm2, %xmm12
    movsd   %xmm12, (%rdx)

    inc     %r9
    jmp     .Lscalar_j

.scalar_next_i:
    inc     %rbx
    jmp     .Lscalar_i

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
