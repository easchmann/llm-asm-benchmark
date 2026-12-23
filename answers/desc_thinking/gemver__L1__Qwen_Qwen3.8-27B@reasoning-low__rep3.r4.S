    .globl gemver
    .type gemver, @function
    .size gemver, . - gemver

gemver:
    # Entry args (System V AMD64 ABI):
    #   rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    #   xmm0=alpha, xmm1=beta
    #   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    # Save stack args to caller-saved regs BEFORE modifying rsp
    mov     8(%rsp),  %r10      # r10 = w
    mov     16(%rsp), %r11      # r11 = x
    mov     24(%rsp), %r14      # r14 = y
    mov     32(%rsp), %r15      # r15 = z

    # Prologue: save callee-saved regs we use
    push    %rbx
    push    %r12
    push    %r14
    push    %r15
    sub     $80, %rsp

    # Local frame (offsets from rsp):
    #   0(%rsp)  = u1
    #   8(%rsp)  = v1
    #   16(%rsp) = u2
    #   24(%rsp) = v2
    #   32(%rsp) = w
    #   40(%rsp) = x
    #   48(%rsp) = y
    #   56(%rsp) = z
    #   64(%rsp) = alpha (8 bytes)
    #   72(%rsp) = beta  (8 bytes)

    mov     %rdx,  0(%rsp)     # u1
    mov     %rcx,  8(%rsp)     # v1
    mov     %r8,   16(%rsp)    # u2
    mov     %r9,   24(%rsp)    # v2
    mov     %r10,  32(%rsp)    # w
    mov     %r11,  40(%rsp)    # x
    mov     %r14,  48(%rsp)    # y
    mov     %r15,  56(%rsp)    # z
    movsd   %xmm0, 64(%rsp)    # alpha
    movsd   %xmm1, 72(%rsp)    # beta

    # Persistent registers:
    #   rbx = n
    #   r12 = A
    mov     %rdi, %rbx
    mov     %rsi, %r12

    test    %rbx, %rbx
    jz      .Lend

    # ================================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ================================================================
    xor     %rax, %rax          # i = 0
.Ls1_outer:
    cmp     %rbx, %rax
    jge     .Ls2

    # Load u1[i] and u2[i]
    mov     0(%rsp), %rcx       # rcx = u1 base
    mov     16(%rsp), %r8       # r8 = u2 base
    movsd   (%rcx, %rax, 8), %xmm0   # xmm0 = u1[i]
    movsd   (%r8,  %rax, 8), %xmm1   # xmm1 = u2[i]

    # Row pointer: A + i*n (in doubles)
    mov     %rbx, %rsi
    imul    %rax, %rsi          # rsi = i * n
    lea     (%r12, %rsi, 8), %rdi   # rdi = &A[i*n]

    # Load v1 and v2 bases
    mov     8(%rsp), %rdx       # rdx = v1
    mov     24(%rsp), %r9       # r9 = v2

    xor     %rcx, %rcx          # j = 0
.Ls1_inner:
    cmp     %rbx, %rcx
    jge     .Ls1_next_i

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%rdx, %rcx, 8), %xmm2   # v1[j]
    mulsd   %xmm0, %xmm2              # u1[i]*v1[j]
    movsd   (%r9,  %rcx, 8), %xmm3   # v2[j]
    mulsd   %xmm1, %xmm3              # u2[i]*v2[j]
    addsd   %xmm2, %xmm3              # u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n+j] += sum
    addsd   (%rdi, %rcx, 8), %xmm3
    movsd   %xmm3, (%rdi, %rcx, 8)

    inc     %rcx
    jmp     .Ls1_inner
.Ls1_next_i:
    inc     %rax
    jmp     .Ls1_outer

    # ================================================================
    # Step 2: x[k] += beta * sum_j A[j*n+k] * y[j]
    #   Equivalent: for j: for k: x[k] += (beta*y[j]) * A[j*n+k]
    # ================================================================
.Ls2:
    xor     %rax, %rax          # j = 0
    mov     48(%rsp), %rcx      # rcx = y
    movsd   72(%rsp), %xmm0     # xmm0 = beta (constant for this step)
.Ls2_outer:
    cmp     %rbx, %rax
    jge     .Ls3

    # Compute beta * y[j]
    movsd   (%rcx, %rax, 8), %xmm1   # y[j]
    mulsd   %xmm0, %xmm1              # beta * y[j]

    # Row pointer: A + j*n
    mov     %rbx, %rsi
    imul    %rax, %rsi
    lea     (%r12, %rsi, 8), %rdi     # &A[j*n]

    # x pointer
    mov     40(%rsp), %rdx            # rdx = x

    xor     %r8, %r8                  # k = 0
.Ls2_inner:
    cmp     %rbx, %r8
    jge     .Ls2_next_j

    # x[k] += (beta*y[j]) * A[j*n+k]
    movsd   (%rdi, %r8, 8), %xmm2     # A[j*n+k]
    mulsd   %xmm1, %xmm2              # (beta*y[j]) * A[j*n+k]
    addsd   (%rdx, %r8, 8), %xmm2     # x[k] += ...
    movsd   %xmm2, (%rdx, %r8, 8)

    inc     %r8
    jmp     .Ls2_inner
.Ls2_next_j:
    inc     %rax
    jmp     .Ls2_outer

    # ================================================================
    # Step 3: x[i] += z[i]
    # ================================================================
.Ls3:
    mov     40(%rsp), %rdx            # rdx = x
    mov     56(%rsp), %rcx            # rcx = z
    xor     %rax, %rax
.Ls3_loop:
    cmp     %rbx, %rax
    jge     .Ls4
    movsd   (%rdx, %rax, 8), %xmm0
    addsd   (%rcx, %rax, 8), %xmm0
    movsd   %xmm0, (%rdx, %rax, 8)
    inc     %rax
    jmp     .Ls3_loop

    # ================================================================
    # Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ================================================================
.Ls4:
    xor     %rax, %rax                # i = 0
    mov     40(%rsp), %rdx            # rdx = x
    mov     32(%rsp), %rcx            # rcx = w
    movsd   64(%rsp), %xmm0           # xmm0 = alpha
.Ls4_outer:
    cmp     %rbx, %rax
    jge     .Lend

    # Row pointer: A + i*n
    mov     %rbx, %rsi
    imul    %rax, %rsi
    lea     (%r12, %rsi, 8), %r8      # r8 = &A[i*n]

    # Accumulate dot product: sum_j A[i*n+j] * x[j]
    xorpd   %xmm1, %xmm1              # xmm1 = 0.0
    xor     %rdi, %rdi                # j = 0
.Ls4_inner:
    cmp     %rbx, %rdi
    jge     .Ls4_next_i
    movsd   (%r8, %rdi, 8), %xmm2     # A[i*n+j]
    mulsd   (%rdx, %rdi, 8), %xmm2    # A[i*n+j] * x[j]
    addsd   %xmm2, %xmm1              # accumulate
    inc     %rdi
    jmp     .Ls4_inner
.Ls4_next_i:
    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm1              # alpha * sum
    addsd   (%rcx, %rax, 8), %xmm1
    movsd   %xmm1, (%rcx, %rax, 8)
    inc     %rax
    jmp     .Ls4_outer

.Lend:
    # Epilogue
    add     $80, %rsp
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret
