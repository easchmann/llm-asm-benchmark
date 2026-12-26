    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save original pointers for later update
    mov     %rsi, %r10          # r10 = original x1 pointer
    mov     %rdx, %r11          # r11 = original x2 pointer

    # Use n in rbx
    mov     %rdi, %rbx

    # Check for n == 0 (though spec says n >= 1)
    test    %rbx, %rbx
    jz      .Ldone

    # We will iterate i from 0 to n-1
    xor     %r12, %r12          # i = 0

.Louter_loop:
    # Compute pointer to A[i][0] = A + i*n
    mov     %rbx, %rax
    imul    %r12, %rax          # rax = i*n
    lea     (%r9,%rax,8), %r13  # r13 = &A[i*n] (double*)

    # Zero accumulators for row i
    vxorpd  %ymm0, %ymm0, %ymm0  # sum_x1_row = 0
    vxorpd  %ymm1, %ymm1, %ymm1  # sum_x2_row = 0

    # Inner loop over j = 0 .. n-1
    xor     %r14, %r14          # j = 0

.Linner_loop:
    # Load A[i,j] and A[j,i]
    mov     (%r13,%r14,8), %xmm2   # A[i*n + j]
    # Compute index for A[j*n + i]
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r12, %rax
    lea     (%r9,%rax,8), %r15     # &A[j*n + i]
    mov     (%r15), %xmm3          # A[j*n + i]

    # Broadcast to ymm with upper lanes unused (just for doubles, we'll use scalar)
    vmovddup %xmm2, %xmm2          # replicate lower double (not needed but safe)
    vmovddup %xmm3, %xmm3

    # Load y_1[j] and y_2[j]
    mov     (%rcx,%r14,8), %xmm4   # y_1[j]
    mov     (%r8,%r14,8), %xmm5    # y_2[j]

    # Multiply and accumulate
    vfmadd231sd %xmm2, %xmm4, %xmm0  # sum_x1_row += A[i,j] * y_1[j]
    vfmadd231sd %xmm3, %xmm5, %xmm1  # sum_x2_row += A[j,i] * y_2[j]

    inc     %r14
    cmp     %rbx, %r14
    jl      .Linner_loop

    # Add row sums to x1[i] and x2[i]
    movsd   (%r10,%r12,8), %xmm6
    addsd   %xmm0, %xmm6
    movsd   %xmm6, (%r10,%r12,8)

    movsd   (%r11,%r12,8), %xmm7
    addsd   %xmm1, %xmm7
    movsd   %xmm7, (%r11,%r12,8)

    inc     %r12
    cmp     %rbx, %r12
    jl      .Louter_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mvt, .-mvt
