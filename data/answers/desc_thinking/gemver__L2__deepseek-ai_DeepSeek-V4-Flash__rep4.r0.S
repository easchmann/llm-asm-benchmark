    .text
    .globl gemver
    .type gemver, @function

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                    # align stack

    # Save parameters
    mov     %rdi, %r12                  # n
    movsd   %xmm0, -8(%rbp)             # alpha
    movsd   %xmm1, -16(%rbp)            # beta
    mov     %rdx, %r13                  # A
    mov     %rcx, %r14                  # u1
    mov     %r8, %r15                   # v1
    mov     %r9, %r10                   # u2 (save in r10)
    # v2 in stack at 16(%rbp) -> after rbp pushes: 16(%rbp)
    mov     16(%rbp), %r11              # v2
    # Also save other pointers
    mov     24(%rbp), %rbx              # w
    mov     32(%rbp), %rcx              # x
    mov     40(%rbp), %rdx              # y
    mov     48(%rbp), %rsi              # z

    # Now addresses: u1,r14; v1,r15; u2,r10; v2,r11; A,r13; w,rbx; x,rcx; y,rdx; z,rsi

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor     %r8, %r8                    # i = 0 (row index)
.Lloop_i:
    cmp     %r12, %r8
    jge     .Lend_step1
    # For each row i:
    # Load u1[i], u2[i]
    movsd   (%r14,%r8,8), %xmm0         # u1[i]
    movsd   (%r10,%r8,8), %xmm1         # u2[i]
    # Broadcast to ymm0, ymm1
    vbroadcastsd %xmm0, %ymm2           # u1[i] broadcast
    vbroadcastsd %xmm1, %ymm3           # u2[i] broadcast
    # Loop over columns j
    xor     %r9, %r9                    # j = 0
.Lloop_j:
    cmp     %r12, %r9
    jge     .Lnext_i
    # Compute A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov     %r12, %rax
    imul    %r8, %rax
    add     %r9, %rax
    lea     (%r13,%rax,8), %rax         # &A[i*n+j]
    # v1[j], v2[j]
    movsd   (%r15,%r9,8), %xmm4         # v1[j]
    movsd   (%r11,%r9,8), %xmm5         # v2[j]
    # Multiply and add
    vmulpd  %ymm4, %ymm2, %ymm6         # u1[i]*v1[j] (but only lower scalar)
    vmulpd  %ymm5, %ymm3, %ymm7         # u2[i]*v2[j]
    vaddpd  %ymm7, %ymm6, %ymm6         # sum
    # Add to A[i,j]
    movsd   (%rax), %xmm8
    vaddsd  %xmm6, %xmm8, %xmm8
    movsd   %xmm8, (%rax)

    inc     %r9
    jmp     .Lloop_j
.Lnext_i:
    inc     %r8
    jmp     .Lloop_i
.Lend_step1:

    # Step 2: x = x + beta * A^T * y + z
    # Since no overlap, we can update x using original A and original x (but x is updated in place)
    # Compute A^T * y -> vector t (we can use a temp buffer on stack)
    # We'll allocate n doubles for temporary t on stack.
    # To do this, we compute: t[j] = sum_i A[i*n+j] * y[i]
    # Then x[j] += beta * t[j] + z[j]

    # Allocate temp buffer: n*8 bytes, align to 16
    mov     %r12, %rax
    shl     $3, %rax                    # n*8
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp                  # allocate
    mov     %rsp, %r9                   # t = r9

    xor     %r8, %r8                    # j = 0 (column index for output t)
.Lloop_j2:
    cmp     %r12, %r8
    jge     .Lend_step2_accum
    # t[j] = sum_i A[i*n+j]*y[i]
    xorps   %xmm0, %xmm0                # sum = 0.0
    xor     %r10, %r10                  # i = 0
.Lloop_i2:
    cmp     %r12, %r10
    jge     .Lstore_t
    # A[i*n+j]
    mov     %r12, %rax
    imul    %r10, %rax
    add     %r8, %rax
    movsd   (%r13,%rax,8), %xmm1
    # y[i]
    movsd   (%rdx,%r10,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lloop_i2
.Lstore_t:
    movsd   %xmm0, (%r9,%r8,8)
    inc     %r8
    jmp     .Lloop_j2
.Lend_step2_accum:

    # Now update x[j] += beta*t[j] + z[j]
    xor     %r8, %r8
.Lloop_j3:
    cmp     %r12, %r8
    jge     .Lend_step2
    # x[j] += beta*t[j] + z[j]
    movsd   (%r9,%r8,8), %xmm0          # t[j]
    movsd   -16(%rbp), %xmm1            # beta
    mulsd   %xmm0, %xmm1                # beta*t[j]
    movsd   (%rsi,%r8,8), %xmm2         # z[j]
    addsd   %xmm2, %xmm1                # beta*t[j]+z[j]
    movsd   (%rcx,%r8,8), %xmm3         # x[j] old
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%r8,8)         # store new x[j]
    inc     %r8
    jmp     .Lloop_j3
.Lend_step2:

    # Step 3: w = w + alpha * A * x   (using updated x)
    # Compute A*x -> vector u (temp on stack)
    # Allocate another n*8 bytes
    mov     %r12, %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r9                   # u = r9

    xor     %r8, %r8                    # i = 0
.Lloop_i4:
    cmp     %r12, %r8
    jge     .Lend_step3_accum
    xorps   %xmm0, %xmm0                # sum = 0
    xor     %r10, %r10                  # j = 0
.Lloop_j4:
    cmp     %r12, %r10
    jge     .Lstore_u
    # A[i*n+j] * x[j]
    mov     %r12, %rax
    imul    %r8, %rax
    add     %r10, %rax
    movsd   (%r13,%rax,8), %xmm1
    movsd   (%rcx,%r10,8), %xmm2        # x[j] (updated)
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lloop_j4
.Lstore_u:
    movsd   %xmm0, (%r9,%r8,8)
    inc     %r8
    jmp     .Lloop_i4
.Lend_step3_accum:

    # Now w[i] += alpha * u[i]
    xor     %r8, %r8
.Lloop_i5:
    cmp     %r12, %r8
    jge     .Ldone
    movsd   (%r9,%r8,8), %xmm0          # u[i]
    movsd   -8(%rbp), %xmm1             # alpha
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%r8,8), %xmm2         # w[i]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%r8,8)
    inc     %r8
    jmp     .Lloop_i5
.Ldone:

    # Free stack
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemver, .-gemver
