    .globl gemver
    .type gemver, @function
    .size gemver, . - gemver

gemver:
    # System V AMD64 ABI:
    #   rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    #   xmm0=alpha, xmm1=beta
    #   [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    # Move args to callee-saved registers
    mov     %rsi, %r12        # r12 = A
    mov     %rdx, %r13        # r13 = u1
    mov     %rcx, %r14        # r14 = v1
    mov     %r8,  %r15        # r15 = u2
    # r9 = v2 (keep)
    mov     %rdi, %rbx        # rbx = n

    # Load stack arguments
    mov     8(%rsp),  %rsi    # rsi = w
    mov     16(%rsp), %rdx    # rdx = x
    mov     24(%rsp), %rcx    # rcx = y
    mov     32(%rsp), %r8     # r8 = z

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp
    movdqa  %xmm0, 0(%rsp)        # save alpha
    movdqa  %xmm1, 16(%rsp)       # save beta
    movdqa  %xmm0, %xmm14         # xmm14 = alpha
    movdqa  %xmm1, %xmm15         # xmm15 = beta

    # Register map (persistent):
    #   rbx=n, r12=A, r13=u1, r14=v1, r15=u2
    #   r9=v2, rsi=w, rdx=x, rcx=y, r8=z
    #   xmm14=alpha, xmm15=beta
    # Scratch: rax, rdi, r10, r11, xmm0-xmm5

    test    %rbx, %rbx
    jz      .Ldone

    # ========== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ==========
    mov     %rbx, %r10            # i = 0
    mov     %r12, %rax            # rax = &A[0]
.Lstep1_i:
    cmp     %rbx, %r10
    jge     .Lstep2
    movsd   0(%r13, %r10, 8), %xmm1    # u1[i]
    movsd   0(%r15, %r10, 8), %xmm2    # u2[i]
    mov     %rbx, %r11            # j = 0
    mov     %rax, %rdi            # rdi = &A[i*n]
.Lstep1_j:
    cmp     %rbx, %r11
    jge     .Lstep1_next_i
    movsd   0(%r14, %r11, 8), %xmm3
    mulsd   %xmm1, %xmm3              # u1[i] * v1[j]
    movsd   0(%r9, %r11, 8), %xmm4
    mulsd   %xmm2, %xmm4              # u2[i] * v2[j]
    addsd   %xmm3, %xmm4              # product sum
    addsd   0(%rdi, %r11, 8), %xmm4   # A[i][j] += product sum
    movsd   %xmm4, 0(%rdi, %r11, 8)
    inc     %r11
    jmp     .Lstep1_j
.Lstep1_next_i:
    inc     %r10
    mov     %rbx, %r11
    sal     $3, %r11
    add     %r11, %rax
    jmp     .Lstep1_i

    # ========== Step 2: x[k] += beta * sum_j A[j][k] * y[j] ==========
.Lstep2:
    # Equivalent: for each row j, x[k] += (beta*y[j]) * A[j][k]
    mov     %rbx, %r10            # j = 0
    mov     %r12, %rax            # rax = &A[0]
.Lstep2_j:
    cmp     %rbx, %r10
    jge     .Lstep3
    movsd   0(%rcx, %r10, 8), %xmm1   # y[j]
    mulsd   %xmm15, %xmm1              # beta * y[j]
    mov     %rbx, %r11            # k = 0
    mov     %rax, %rdi            # rdi = &A[j*n]
.Lstep2_k:
    cmp     %rbx, %r11
    jge     .Lstep2_next_j
    movsd   0(%rdi, %r11, 8), %xmm2
    mulsd   %xmm1, %xmm2              # (beta*y[j]) * A[j][k]
    addsd   0(%rdx, %r11, 8), %xmm2   # x[k] += (beta*y[j])*A[j][k]
    movsd   %xmm2, 0(%rdx, %r11, 8)
    inc     %r11
    jmp     .Lstep2_k
.Lstep2_next_j:
    inc     %r10
    mov     %rbx, %r11
    sal     $3, %r11
    add     %r11, %rax
    jmp     .Lstep2_j

    # ========== Step 3: x[i] += z[i] ==========
.Lstep3:
    mov     %rbx, %r10            # i = 0
.Lstep3_i:
    cmp     %rbx, %r10
    jge     .Lstep4
    movsd   0(%rdx, %r10, 8), %xmm1
    addsd   0(%r8, %r10, 8), %xmm1
    movsd   %xmm1, 0(%rdx, %r10, 8)
    inc     %r10
    jmp     .Lstep3_i

    # ========== Step 4: w[i] += alpha * sum_j A[i][j] * x[j] ==========
.Lstep4:
    mov     %rbx, %r10            # i = 0
    mov     %r12, %rax            # rax = &A[0]
.Lstep4_i:
    cmp     %rbx, %r10
    jge     .Ldone
    xorpd   %xmm1, %xmm1          # sum = 0.0
    mov     %rbx, %r11            # j = 0
    mov     %rax, %rdi            # rdi = &A[i*n]
.Lstep4_j:
    cmp     %rbx, %r11
    jge     .Lstep4_next_i
    movsd   0(%rdi, %r11, 8), %xmm2
    mulsd   0(%rdx, %r11, 8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %r11
    jmp     .Lstep4_j
.Lstep4_next_i:
    mulsd   %xmm14, %xmm1         # alpha * sum
    addsd   0(%rsi, %r10, 8), %xmm1
    movsd   %xmm1, 0(%rsi, %r10, 8)
    inc     %r10
    mov     %rbx, %r11
    sal     $3, %r11
    add     %r11, %rax
    jmp     .Lstep4_i

.Ldone:
    movdqa  0(%rsp), %xmm14
    movdqa  16(%rsp), %xmm15
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
