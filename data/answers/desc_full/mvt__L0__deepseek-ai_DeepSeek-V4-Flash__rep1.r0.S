    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Function signature: void mvt(long n, double *x1, double *double *x2, 
    #                              const double *y_1, const double *y_2, const double *A)
    # System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # alignment

    mov     %rdi, %r15        # n
    mov     %rsi, %rbx        # x1
    mov     %rdx, %r12        # x2
    mov     %rcx, %r13        # y_1
    mov     %r8, %r14         # y_2
    mov     %r9, %rbp         # A (will use rbp for A base)

    test    %r15, %r15
    jle     .Ldone            # if n <= 0, return

    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    xor     %r10, %r10        # i = 0
.Lloop1_i:
    # Compute row offset: i*n
    mov     %r10, %rax
    imul    %r15, %rax
    lea     (%rbp, %rax, 8), %r11   # row pointer into A

    # Initialize accumulator for this row
    xorpd   %xmm0, %xmm0     # sum = 0

    # Vectorized loop for j
    xor     %rcx, %rcx        # j = 0
    mov     %r15, %rdx        # n
    test    %rdx, %rdx
    je      .Lrow1_done

    # Check if we can vectorize 4 elements at a time
    mov     %rdx, %rax
    shr     $2, %rax          # number of 4-element vectors
    je      .Lrow1_scalar_tail

    # Main vectorized loop
.Lrow1_vec:
    vmovupd (%r11, %rcx, 8), %ymm1    # A[i*n+j .. j+3]
    vmovupd (%r13, %rcx, 8), %ymm2    # y_1[j .. j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # sum += A*y
    add     $4, %rcx
    dec     %rax
    jnz     .Lrow1_vec

    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lrow1_scalar_tail:
    # Handle remaining elements (0..3)
    cmp     %rdx, %rcx
    jge     .Lrow1_done
.Lrow1_tail:
    vmovsd  (%r11, %rcx, 8), %xmm1
    vmulsd  (%r13, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    cmp     %rdx, %rcx
    jl      .Lrow1_tail

.Lrow1_done:
    # Add sum to x1[i]
    vaddsd  (%rbx, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %r10, 8)

    inc     %r10
    cmp     %r15, %r10
    jl      .Lloop1_i

    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    xor     %r10, %r10        # i = 0
.Lloop2_i:
    # Initialize accumulator
    xorpd   %xmm0, %xmm0

    xor     %rcx, %rcx        # j = 0
    mov     %r15, %rdx        # n

    # Vectorized loop
    mov     %rdx, %rax
    shr     $2, %rax
    je      .Lrow2_scalar_tail

.Lrow2_vec:
    # Compute pointer to A[j*n+i]  (transposed access)
    mov     %rcx, %rsi
    imul    %r15, %rsi
    add     %r10, %rsi
    lea     (%rbp, %rsi, 8), %rdi

    vmovupd (%rdi), %ymm1           # A[j*n+i .. j*n+i+3] but note: this is actually A[(j+k)*n+i] for k=0..3? 
    # Actually we need A[(j+k)*n+i], which is not contiguous! 
    # So we need to handle this differently - we'll do scalar loop for second loop

    # Since transposed access is not contiguous in memory, 
    # we'll do scalar processing for this loop
    jmp     .Lrow2_scalar_all

.Lrow2_scalar_all:
    # Fallback: scalar loop
    xor     %rcx, %rcx
.Lrow2_scalar:
    mov     %rcx, %rsi
    imul    %r15, %rsi
    add     %r10, %rsi
    movsd   (%rbp, %rsi, 8), %xmm1   # A[j*n+i]
    mulsd   (%r14, %rcx, 8), %xmm1   # * y_2[j]
    addsd   %xmm1, %xmm0
    inc     %rcx
    cmp     %rdx, %rcx
    jl      .Lrow2_scalar

.Lrow2_done:
    # Add to x2[i]
    vaddsd  (%r12, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %r10, 8)

    inc     %r10
    cmp     %r15, %r10
    jl      .Lloop2_i

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mvt, .-mvt
