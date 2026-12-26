    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers and align stack
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                    # align to 16 after 6 pushes (48) + rbp (8) = 56? actually let's recalc.
    # After push rbp (8), rsp is 8 mod 16. Then 5 pushes => 40 more, rsp is 48 mod 16 = 0. Then sub 8 => rsp is 8 mod 16, ok for alignment? Actually we need rsp %16 == 0 before calls? No calls, so it's fine. But for SSE aligned loads we might want 16-byte alignment. We'll handle that separately.

    # Save parameters in registers
    mov     %rdi, %r12                  # n
    movsd   %xmm0, -8(%rbp)             # alpha
    movsd   %xmm1, -16(%rbp)            # beta
    mov     %rdx, %r13                  # A
    mov     %rcx, %r14                  # u1
    mov     %r8, %r15                   # v1
    mov     %r9, %r10                   # u2 (save)
    # v2 is at 16(%rbp) (after rbp and return address? let's compute offsets)
    # At entry, %rsp points to return address. After push rbp, rsp-8, so 16(%rbp) = original stack arg1 (v2) ??? Check: At entry: rsp points to return address (8 bytes). After push rbp, rsp = rsp-8, rbp = rsp. So 8(%rbp) = return address, 16(%rbp) = arg7 (v2). Good.
    mov     16(%rbp), %r11              # v2
    mov     24(%rbp), %rbx              # w
    mov     32(%rbp), %rcx              # x
    mov     40(%rbp), %rdx              # y
    mov     48(%rbp), %rsi              # z

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor     %r8, %r8                    # i = 0
.Lloop_i:
    cmp     %r12, %r8
    jge     .Lend_step1
    # Load u1[i], u2[i]
    movsd   (%r14,%r8,8), %xmm0
    movsd   (%r10,%r8,8), %xmm1
    vbroadcastsd %xmm0, %ymm2           # u1[i] broadcast
    vbroadcastsd %xmm1, %ymm3           # u2[i] broadcast
    # Loop j
    xor     %r9, %r9                    # j = 0
.Lloop_j:
    cmp     %r12, %r9
    jge     .Lnext_i
    # A[i*n + j]
    mov     %r12, %rax
    imul    %r8, %rax
    add     %r9, %rax
    lea     (%r13,%rax,8), %rax
    # v1[j], v2[j]
    movsd   (%r15,%r9,8), %xmm4
    movsd   (%r11,%r9,8), %xmm5
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %xmm4, %xmm2, %xmm6
    vmulpd  %xmm5, %xmm3, %xmm7
    vaddpd  %xmm7, %xmm6, %xmm6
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

    # Step 2: x = x + beta*A^T*y + z
    # Compute t = A^T*y, store in temp buffer.
    # Allocate n*8 bytes on stack. To ensure alignment, we'll do:
    mov     %r12, %rax
    shl     $3, %rax                    # n*8
    mov     %rax, %r9                   # size
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp                  # allocate
    mov     %rsp, %r9                   # t = rsp

    # Zero t? We'll fill it.
    xor     %r8, %r8                    # j = 0
.Lloop_j2:
    cmp     %r12, %r8
    jge     .Lend_step2_accum
    xorps   %xmm0, %xmm0                # sum = 0.0
    xor     %r10, %r10                  # i = 0
.Lloop_i2:
    cmp     %r12, %r10
    jge     .Lstore_t
    # A[i*n + j]
    mov     %r12, %rax
    imul    %r10, %rax
    add     %r8, %rax
    movsd   (%r13,%rax,8), %xmm1
    movsd   (%rdx,%r10,8), %xmm2        # y[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lloop_i2
.Lstore_t:
    movsd   %xmm0, (%r9,%r8,8)
    inc     %r8
    jmp     .Lloop_j2
.Lend_step2_accum:

    # Update x[j] += beta*t[j] + z[j]
    xor     %r8, %r8
.Lloop_j3:
    cmp     %r12, %r8
    jge     .Lend_step2
    movsd   (%r9,%r8,8), %xmm0          # t[j]
    movsd   -16(%rbp), %xmm1            # beta
    mulsd   %xmm0, %xmm1
    movsd   (%rsi,%r8,8), %xmm2         # z[j]
    addsd   %xmm2, %xmm1
    movsd   (%rcx,%r8,8), %xmm3         # x[j] old
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%r8,8)
    inc     %r8
    jmp     .Lloop_j3
.Lend_step2:

    # Step 3: w = w + alpha*A*x (using updated x)
    # Compute u = A*x
    # Allocate another n*8, but we can reuse previous allocation? We'll just allocate another.
    mov     %r12, %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r9                   # u = rsp

    xor     %r8, %r8                    # i = 0
.Lloop_i4:
    cmp     %r12, %r8
    jge     .Lend_step3_accum
    xorps   %xmm0, %xmm0
    xor     %r10, %r10                  # j = 0
.Lloop_j4:
    cmp     %r12, %r10
    jge     .Lstore_u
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

    # w[i] += alpha*u[i]
    xor     %r8, %r8
.Lloop_i5:
    cmp     %r12, %r8
    jge     .Ldone
    movsd   (%r9,%r8,8), %xmm0          # u[i]
    movsd   -8(%rbp), %xmm1             # alpha
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%r8,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%r8,8)
    inc     %r8
    jmp     .Lloop_i5
.Ldone:

    # Restore stack
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemver, .-gemver
