    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A

syrk:
    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Store arguments in callee-saved registers
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    mov     %rdx, %r14          # r14 = C
    mov     %rcx, %r15          # r15 = A

    # Broadcast alpha and beta to all elements of xmm
    # (we'll use scalar SSE for simplicity and compatibility)
    movsd   %xmm0, %xmm10       # xmm10 = alpha
    movsd   %xmm1, %xmm11       # xmm11 = beta

    xor     %rbx, %rbx          # i = 0

.row_loop:
    cmp     %r12, %rbx
    jge     .done

    # Compute C_row = &C[i*n]
    mov     %rbx, %rax
    imul    %r12, %rax
    shl     $3, %rax            # multiply by 8 (sizeof(double))
    lea     (%r14,%rax), %r10   # r10 = &C[i*n]

    # First: multiply diagonal and lower triangle by beta
    xor     %r11, %r11          # j = 0

.beta_loop:
    cmp     %rbx, %r11
    jg      .beta_done

    # C[i*n + j] *= beta
    movsd   (%r10,%r11,8), %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, (%r10,%r11,8)

    inc     %r11
    jmp     .beta_loop

.beta_done:

    # Now for k = 0 to m-1
    xor     %rcx, %rcx          # k = 0

.k_loop:
    cmp     %r13, %rcx
    jge     .k_done

    # Compute A_row_ptr = &A[i*m + k]
    mov     %rbx, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    shl     $3, %rax
    lea     (%r15,%rax), %r8    # r8 = &A[i*m + k]

    # Load alpha * A[i*m+k]
    movsd   (%r8), %xmm0
    mulsd   %xmm10, %xmm0       # xmm0 = alpha * A[i*m+k]

    # For j = 0 to i (inclusive)
    xor     %r11, %r11          # j = 0

.j_loop:
    cmp     %rbx, %r11
    jg      .j_done

    # C[i*n + j] += alpha * A[i*m + k] * A[j*m + k]
    # Compute A[j*m + k] address
    mov     %r11, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    shl     $3, %rax
    lea     (%r15,%rax), %r9    # r9 = &A[j*m + k]

    movsd   (%r9), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = alpha * A[i*m+k] * A[j*m+k]
    movsd   (%r10,%r11,8), %xmm2
    addsd   %xmm2, %xmm1        # xmm1 = old_C + alpha*A[i][k]*A[j][k]
    movsd   %xmm1, (%r10,%r11,8)

    inc     %r11
    jmp     .j_loop

.j_done:

    inc     %rcx
    jmp     .k_loop

.k_done:

    inc     %rbx
    jmp     .row_loop

.done:
    # Restore registers and return
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
