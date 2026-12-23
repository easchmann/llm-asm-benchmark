    .file   "gemver.S"
    .text
    .globl  gemver
    .type   gemver, @function

    # Registers (System V AMD64):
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
    push    %r11
    push    %r10

    # After 8 pushes, stack frame is 64 bytes.
    # Original stack at entry:
    #   [%rsp+0]  = v2
    #   [%rsp+8]  = w
    #   [%rsp+16] = x
    #   [%rsp+24] = y
    #   [%rsp+32] = z
    # After 8 pushes (64 bytes), these are now at:
    #   [%rsp+64] = v2
    #   [%rsp+72] = w
    #   [%rsp+80] = x
    #   [%rsp+88] = y
    #   [%rsp+96] = z

    # Load saved arguments
    mov     64(%rsp), %r10    # r10 = v2
    mov     72(%rsp), %r11    # r11 = w
    mov     80(%rsp), %rbp    # rbp = x
    mov     88(%rsp), %rcx    # rcx = y
    mov     96(%rsp), %r8     # r8  = z

    # Save n and other pointer args
    mov     %rdi, %r12        # r12 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r14        # r14 = u1 (save before overwriting rcx)
    mov     %r8,  %r15        # r15 = v1 (save before overwriting r8)
    mov     %r9,  %rbx        # rbx = u2

    # Save alpha and beta to stack (since we'll clobber xmm regs)
    # Use local frame space: subtract 32 from rsp for 2 doubles
    sub     $32, %rsp
    movsd   %xmm0, -8(%rsp)    # alpha at rsp-8
    movsd   %xmm1, -16(%rsp)   # beta at rsp-16

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all i,j
    # r12 = n, r13 = A, r14 = u1, r15 = v1, rbx = u2, r10 = v2

.Lrow1:
    mov     %r12, %r9         # i = n (we'll count down with rax)
    xor     %rax, %rax        # i = 0

.Lrow1_loop:
    # Load u1[i] and u2[i]
    movsd   (%r14, %rax, 8), %xmm2   # xmm2 = u1[i]
    movsd   (%rbx, %rax, 8), %xmm3   # xmm3 = u2[i]

    # Inner loop over j
    xor     %rdx, %rdx        # j = 0
    mov     %r12, %rsi        # n for comparison

.Lcol1_loop:
    # Load v1[j] and v2[j]
    movsd   (%r15, %rdx, 8), %xmm4   # xmm4 = v1[j]
    movsd   (%r10, %rdx, 8), %xmm5   # xmm5 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm4, %xmm2        # xmm2 = u1[i] * v1[j]
    mulsd   %xmm5, %xmm3        # xmm3 = u2[i] * v2[j]
    addsd   %xmm3, %xmm2        # xmm2 = u1[i]*v1[j] + u2[i]*v2[j]

    # Compute address of A[i][j]: A + (i*n + j)*8
    mov     %rax, %rdx          # temp: i
    imul    %r12, %rdx          # rdx = i*n
    # Wait, we need j in rdx for the loop. Let me use a different reg.
    # Let me redo: use rsi for the index computation.

    # Recompute: we need to save j separately
    # Actually, let me restructure. Use rax for i, rdx for j.
    # Address = A + (rax*r12 + rdx) * 8
    mov     %rax, %rsi
    imul    %r12, %rsi          # rsi = i*n
    add     %rdx, %rsi          # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r11  # r11 = &A[i][j]

    movsd   (%r11), %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, (%r11)

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol1_loop

    # End of inner loop, next row
    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow1_loop

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd   -16(%rsp), %xmm1    # beta

    xor     %rax, %rax          # i = 0

.Lrow2_loop:
    xorpd   %xmm2, %xmm2        # sum = 0
    xor     %rdx, %rdx          # j = 0

.Lcol2_loop:
    # A[j][i] is at A + (j*n + i)*8
    mov     %rdx, %rsi
    imul    %r12, %rsi          # rsi = j*n
    add     %rax, %rsi          # rsi = j*n + i
    lea     (%r13, %rsi, 8), %r11  # &A[j][i]

    movsd   (%r11), %xmm3       # xmm3 = A[j][i]
    movsd   (%rcx, %rdx, 8), %xmm4   # xmm4 = y[j]
    mulsd   %xmm4, %xmm3        # xmm3 = A[j][i] * y[j]
    addsd   %xmm3, %xmm2        # sum += A[j][i] * y[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol2_loop

    # x[i] += beta * sum
    mulsd   %xmm1, %xmm2        # xmm2 = beta * sum
    lea     (%rbp, %rax, 8), %r11  # &x[i]
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow2_loop

    # Phase 3: x[i] += z[i]
    xor     %rax, %rax          # i = 0

.Lrow3_loop:
    lea     (%rbp, %rax, 8), %r11  # &x[i]
    lea     (%r8,  %rax, 8), %r9   # &z[i]
    movsd   (%r9), %xmm2
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow3_loop

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd   -8(%rsp), %xmm1     # alpha

    xor     %rax, %rax          # i = 0

.Lrow4_loop:
    xorpd   %xmm2, %xmm2        # sum = 0
    xor     %rdx, %rdx          # j = 0

.Lcol4_loop:
    # A[i][j] is at A + (i*n + j)*8
    mov     %rax, %rsi
    imul    %r12, %rsi          # rsi = i*n
    add     %rdx, %rsi          # rsi = i*n + j
    lea     (%r13, %rsi, 8), %r11  # &A[i][j]

    movsd   (%r11), %xmm3       # xmm3 = A[i][j]
    lea     (%rbp, %rdx, 8), %r9   # &x[j]
    movsd   (%r9), %xmm4        # xmm4 = x[j]
    mulsd   %xmm4, %xmm3        # xmm3 = A[i][j] * x[j]
    addsd   %xmm3, %xmm2        # sum += A[i][j] * x[j]

    inc     %rdx
    cmp     %r12, %rdx
    jb      .Lcol4_loop

    # w[i] += alpha * sum
    mulsd   %xmm1, %xmm2        # xmm2 = alpha * sum
    lea     (%r11, 0), %r11     # This line was the problem - invalid scale 0
    # Actually, let's just compute w[i] address properly
    lea     (%r10, %rax, 8), %r11  # &w[i] (r10 was v2, now free)
    movsd   (%r11), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    inc     %rax
    cmp     %r12, %rax
    jb      .Lrow4_loop

    # Epilogue
    add     $32, %rsp
    pop     %r10
    pop     %r11
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .ident  "GCC: (x86_64)"
