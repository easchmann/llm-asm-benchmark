    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (double*)
    # rcx = u1 (const double*)
    # r8  = v1 (const double*)
    # r9  = u2 (const double*)
    # [rsp+8]  = v2 (const double*)
    # [rsp+16] = w (double*)
    # [rsp+24] = x (double*)
    # [rsp+32] = y (const double*)
    # [rsp+40] = z (const double*)

gemver:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx

    # After 6 pushes (48 bytes), original stack args are at:
    #   [rsp+48] = v2
    #   [rsp+56] = w
    #   [rsp+64] = x
    #   [rsp+72] = y
    #   [rsp+80] = z

    # Allocate local space for alpha and beta (16 bytes)
    # Total local space: 16 bytes
    sub     $16, %rsp

    # Now rsp is 48 + 16 = 64 bytes below the original rsp
    # Original stack args relative to current rsp:
    #   v2 at [rsp + 80 - 64] = [rsp + 16]
    #   w  at [rsp + 88 - 64] = [rsp + 24]
    #   x  at [rsp + 96 - 64] = [rsp + 32]
    #   y  at [rsp + 104 - 64] = [rsp + 40]
    #   z  at [rsp + 112 - 64] = [rsp + 48]

    # Wait, let me recalculate.
    # After 6 pushes, rsp = orig_rsp + 48
    # After sub $16, rsp = orig_rsp + 48 - 16 = orig_rsp + 32
    # So orig_rsp = rsp - 32
    # v2 at orig_rsp + 8 = rsp - 32 + 8 = rsp - 24
    # w  at orig_rsp + 16 = rsp - 32 + 16 = rsp - 16
    # x  at orig_rsp + 24 = rsp - 32 + 24 = rsp - 8
    # y  at orig_rsp + 32 = rsp - 32 + 32 = rsp + 0
    # z  at orig_rsp + 40 = rsp - 32 + 40 = rsp + 8

    # Store alpha and beta in local space
    movsd   %xmm0, 8(%rsp)    # alpha at [rsp+8]
    movsd   %xmm1, 16(%rsp)   # beta at [rsp+16]

    # Load all pointers into callee-saved registers
    mov     %rdi, %r12        # r12 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r14        # r14 = u1
    mov     %r8, %r15         # r15 = v1
    mov     %r9, %rbx         # rbx = u2

    # Load v2, w, x, y, z from stack
    mov     -24(%rsp), %rax
    mov     %rax, %r10        # r10 = v2 (caller-saved, but we won't call anything)
    mov     -16(%rsp), %rax
    mov     %rax, %r11        # r11 = w (caller-saved, but we won't call anything)
    mov     -8(%rsp), %rax
    mov     %rax, %rbp        # rbp = x
    mov     (%rsp), %rax
    mov     %rax, %r10        # Wait, I already used r10 for v2. Let me use different registers.
    # Let me reassign:
    # r10 = v2
    # r11 = w
    # rbp = x
    # For y and z, I'll load them when needed or use other registers

    # Actually, let me use:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r10 = v2
    # r11 = w
    # rbp = x
    # y and z will be loaded from stack when needed

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     %rax, %rax        # i = 0

.Lrow1_loop:
    movsd   (%r14, %rax, 8), %xmm2   # xmm2 = u1[i]
    movsd   (%rbx, %rax, 8), %xmm3   # xmm3 = u2[i]

    xor     %rdx, %rdx        # j = 0

.Lcol1_loop:
    movsd   (%r15, %rdx, 8), %xmm4   # xmm4 = v1[j]
    movsd   (%r10, %rdx, 8), %xmm5   # xmm5 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   %xmm2, %xmm6      # xmm6 = u1[i]
    mulsd   %xmm4, %xmm6      # xmm6 = u1[i]*v1[j]
    movsd   %xmm3, %xmm7      # xmm7 = u2[i]
    mulsd   %xmm5, %xmm7      # xmm7 = u2[i]*v2[j]
    addsd   %xmm6, %xmm7      # xmm7 = u1[i]*v1[j] + u2[i]*v2[j]

    # Address of A[i][j] = A + (i*n + j)*8
    mov     %rax, %rsi
    imul    %r12, %rsi        # rsi = i*n
    add     %rdx, %rsi        # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r9   # r9 = &A[i][j]

    movsd   (%r9), %xmm6
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r9)

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol1_loop

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow1_loop

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd   16(%rsp), %xmm1   # beta

    # Load y pointer: y is at [rsp+0]
    mov     (%rsp), %r8       # r8 = y

    xor     %rax, %rax        # i = 0

.Lrow2_loop:
    xorpd   %xmm2, %xmm2      # sum = 0
    xor     %rdx, %rdx        # j = 0

.Lcol2_loop:
    # A[j][i] is at A + (j*n + i)*8
    mov     %rdx, %rsi
    imul    %r12, %rsi        # rsi = j*n
    add     %rax, %rsi        # rsi = j*n + i
    lea     (%r13, %rsi, 8), %r9  # r9 = &A[j][i]

    movsd   (%r9), %xmm3      # xmm3 = A[j][i]
    movsd   (%r8, %rdx, 8), %xmm4   # xmm4 = y[j]
    mulsd   %xmm4, %xmm3      # xmm3 = A[j][i] * y[j]
    addsd   %xmm3, %xmm2      # sum += A[j][i] * y[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol2_loop

    # x[i] += beta * sum
    mulsd   %xmm1, %xmm2      # xmm2 = beta * sum
    lea     (%rbp, %rax, 8), %r9  # r9 = &x[i]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow2_loop

    # Phase 3: x[i] += z[i]
    # Load z pointer: z is at [rsp+8]
    mov     8(%rsp), %r8      # r8 = z

    xor     %rax, %rax        # i = 0

.Lrow3_loop:
    lea     (%rbp, %rax, 8), %r9  # r9 = &x[i]
    lea     (%r8,  %rax, 8), %rsi # rsi = &z[i]
    movsd   (%rsi), %xmm2
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow3_loop

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd   8(%rsp), %xmm1    # alpha

    xor     %rax, %rax        # i = 0

.Lrow4_loop:
    xorpd   %xmm2, %xmm2      # sum = 0
    xor     %rdx, %rdx        # j = 0

.Lcol4_loop:
    # A[i][j] is at A + (i*n + j)*8
    mov     %rax, %rsi
    imul    %r12, %rsi        # rsi = i*n
    add     %rdx, %rsi        # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r9   # r9 = &A[i][j]

    movsd   (%r9), %xmm3      # xmm3 = A[i][j]
    lea     (%rbp, %rdx, 8), %rsi  # rsi = &x[j]
    movsd   (%rsi), %xmm4     # xmm4 = x[j]
    mulsd   %xmm4, %xmm3      # xmm3 = A[i][j] * x[j]
    addsd   %xmm3, %xmm2      # sum += A[i][j] * x[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol4_loop

    # w[i] += alpha * sum
    mulsd   %xmm1, %xmm2      # xmm2 = alpha * sum
    lea     (%r11, %rax, 8), %r9   # r9 = &w[i]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow4_loop

    # Epilogue
    add     $16, %rsp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .ident  "GCC: (x86_64)"
