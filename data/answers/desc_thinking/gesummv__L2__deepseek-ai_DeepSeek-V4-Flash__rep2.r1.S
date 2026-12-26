.globl gesummv
.text

# void gesummv(long n, double alpha, double beta, 
#              const double *A, const double *B, 
#              double *tmp, const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta
# rcx = A, r8 = B, r9 = tmp
# Stack: rsp+8 = x, rsp+16 = y

gesummv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $56, %rsp           # align stack, room for alpha/beta copies

    # Save alpha and beta on stack (callee-saved area)
    vmovsd  %xmm0, -8(%rbp)
    vmovsd  %xmm1, -16(%rbp)

    # Load x and y from stack
    mov     16(%rbp), %r10      # x
    mov     24(%rbp), %r11      # y

    mov     %rdi, %rax          # rax = n

    # Zero out tmp array in 8-byte chunks
    xor     %r12, %r12
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %rax, %r13
    mov     %r9, %r14
.Lzero_tmp:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm0, (%r14,%r12,8)
    inc     %r12
    cmp     %r12, %rax
    jne     .Lzero_tmp
.Lzero_done:

    # Main loop over rows i = 0 to n-1
    xor     %r12, %r12          # i = 0
.Lrow_loop:
    cmp     %rax, %r12
    jge     .Lrow_done

    # Compute tmp[i] = sum_j A[i][j] * x[j]  (vectorized, unrolled by 4)
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator
    xor     %r13, %r13             # j = 0
    imul    %rax, %r14, %r15       # r15 = n * i
    lea     (%rcx,%r15,8), %rbx    # A row base

    # Process in chunks of 4
    mov     %rax, %r14
    shr     $2, %r14               # r14 = n/4 (integer)
    test    %r14, %r14
    jz      .Ltail_A

.Lloop_A4:
    vmovupd (%rbx,%r13,8), %ymm1
    vmovupd (%r10,%r13,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $4, %r13
    dec     %r14
    jnz     .Lloop_A4

.Ltail_A:
    # Remaining 0..3 elements
    cmp     %r13, %rax
    jle     .Lreduce_A
.Ltail_A1:
    vmovsd  (%rbx,%r13,8), %xmm1
    vmovsd  (%r10,%r13,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc     %r13
    cmp     %r13, %rax
    jg      .Ltail_A1

.Lreduce_A:
    # Reduce ymm0 to scalar (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper

    vmovsd  %xmm0, (%r9,%r12,8)     # store tmp[i]

    # Compute y[i] = alpha*tmp[i] + beta * sum_j B[i][j]*x[j]
    vmovsd  -8(%rbp), %xmm1         # alpha
    vmulsd  %xmm0, %xmm1, %xmm0     # alpha * tmp[i]

    # Compute Bx[i] similarly
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r13, %r13
    imul    %rax, %r15, %r15        # r15 = n*i
    lea     (%r8,%r15,8), %rbx      # B row base

    mov     %rax, %r14
    shr     $2, %r14
    test    %r14, %r14
    jz      .Ltail_B

.Lloop_B4:
    vmovupd (%rbx,%r13,8), %ymm2
    vmovupd (%r10,%r13,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1
    add     $4, %r13
    dec     %r14
    jnz     .Lloop_B4

.Ltail_B:
    cmp     %r13, %rax
    jle     .Lreduce_B
.Ltail_B1:
    vmovsd  (%rbx,%r13,8), %xmm2
    vmovsd  (%r10,%r13,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1
    inc     %r13
    cmp     %r13, %rax
    jg      .Ltail_B1

.Lreduce_B:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vzeroupper

    vmovsd  -16(%rbp), %xmm2        # beta
    vmulsd  %xmm1, %xmm2, %xmm2     # beta * Bx[i]
    vaddsd  %xmm2, %xmm0, %xmm0     # y[i]

    vmovsd  %xmm0, (%r11,%r12,8)    # store y[i]

    inc     %r12
    jmp     .Lrow_loop

.Lrow_done:
    add     $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
