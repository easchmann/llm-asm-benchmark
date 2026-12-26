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
    mov     %rsp, %rbp

    # Prologue setup
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    mov     %rdx, %r14          # r14 = C
    mov     %rcx, %r15          # r15 = A

    # Broadcast alpha and beta to all elements of ymm
    vbroadcastsd  %xmm0, %ymm8   # ymm8 = alpha (broadcast)
    vbroadcastsd  %xmm1, %ymm9   # ymm9 = beta (broadcast)

    # Compute some sizes for loops
    # We'll use:
    # rbx = current row index i
    # r9  = row pointer offset for C

    xor     %rbx, %rbx          # i = 0

.row_loop:
    # For each row i
    cmp     %r12, %rbx
    jge     .done

    # Compute C_row = &C[i*n]
    mov     %rbx, %rax
    imul    %r12, %rax
    shl     $3, %rax            # multiply by 8 (sizeof(double))
    lea     (%r14,%rax), %r10   # r10 = &C[i*n]

    # First: multiply diagonal and lower triangle by beta
    # j from 0 to i (inclusive)
    xor     %r11, %r11          # j = 0

.beta_loop:
    cmp     %rbx, %r11
    jg      .beta_done

    # C[i*n + j] *= beta
    mov     (%r10,%r11,8), %xmm0
    vmulsd  %xmm0, %xmm9, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)

    inc     %r11
    jmp     .beta_loop

.beta_done:

    # Now for k = 0 to m-1
    xor     %rcx, %rcx          # k = 0 (use rcx as k)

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
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0 # xmm0 = alpha * A[i*m+k]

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

    vmovsd  (%r9), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1 # xmm1 = alpha * A[i*m+k] * A[j*m+k]
    vmovsd  (%r10,%r11,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm3
    vmovsd  %xmm3, (%r10,%r11,8)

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
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
