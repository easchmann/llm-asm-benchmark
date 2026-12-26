.text
.globl mvt

mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10         # r10 = n
    mov     %rsi, %r11         # r11 = x1
    mov     %rdx, %r12         # r12 = x2
    mov     %rcx, %r13         # r13 = y_1
    mov     %r8,  %r14         # r14 = y_2
    mov     %r9,  %r15         # r15 = A

    # ---- Part 1: x1 += A * y_1 ----
    # x1[i] += sum_j A[i*n+j] * y_1[j]
    xor     %rax, %rax         # i = 0

.L_p1_outer:
    cmp     %r10, %rax
    je      .L_p1_done

    # row_ptr = &A[i*n]
    mov     %rax, %rbx
    imul    %r10, %rbx         # rbx = i * n
    shl     $3, %rbx            # rbx = i * n * 8
    add     %r15, %rbx          # rbx = &A[i*n]

    # Dot product: sum(A[i*n+j] * y_1[j]) for j = 0..n-1
    lea     (%r13), %rdx       # rdx = &y_1[0]
    mov     %r10, %rcx         # rcx = n
    xorpd   %xmm0, %xmm0       # accumulator = 0.0

.L_p1_dot:
    movsd   (%rbx), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rbx
    add     $8, %rdx
    dec     %rcx
    jne     .L_p1_dot

    # x1[i] += result
    movsd   (%r11), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11)
    add     $8, %r11

    inc     %rax
    jmp     .L_p1_outer

.L_p1_done:

    # ---- Part 2: x2 += A^T * y_2 ----
    # x2[i] += sum_j A[j*n+i] * y_2[j]
    # Loop over rows j of A; for each row, add A[j*n+i]*y_2[j] to x2[i]
    xor     %rax, %rax         # j = 0

.L_p2_outer:
    cmp     %r10, %rax
    je      .L_p2_done

    # Load y_2[j]
    mov     %rax, %rdx
    shl     $3, %rdx
    add     %r14, %rdx
    movsd   (%rdx), %xmm5      # xmm5 = y_2[j]

    # row_ptr = &A[j*n]
    mov     %rax, %rbx
    imul    %r10, %rbx
    shl     $3, %rbx
    add     %r15, %rbx

    # For each i: x2[i] += A[j*n+i] * y_2[j]
    mov     %r12, %rcx         # rcx = &x2[0]
    mov     %r10, %r11         # r11 = n (reuse r11, x1 no longer needed)

.L_p2_inner:
    movsd   (%rbx), %xmm1
    mulsd   %xmm5, %xmm1
    movsd   (%rcx), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    add     $8, %rbx
    add     $8, %rcx
    dec     %r11
    jne     .L_p2_inner

    inc     %rax
    jmp     .L_p2_outer

.L_p2_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
