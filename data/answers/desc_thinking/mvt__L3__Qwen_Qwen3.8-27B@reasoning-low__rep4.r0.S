.text
.globl mvt

mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    mov     %rdi, %r10         # r10 = n
    mov     %rsi, %r11         # r11 = x1
    mov     %rdx, %r12         # r12 = x2
    mov     %rcx, %r13         # r13 = y_1
    mov     %r8,  %r14         # r14 = y_2
    mov     %r9,  %r15         # r15 = A

    # ---- Part 1: x1 += A * y_1 ----
    xor     %rax, %rax         # i = 0

.L_p1_outer:
    cmp     %r10, %rax
    je      .L_p1_done

    # row_ptr = A + i * n * 8
    mov     %rax, %rbx
    imul    %r10, %rbx, %rbx   # rbx = i * n
    shl     $3, %rbx            # rbx = i * n * 8 (bytes)
    add     %r15, %rbx          # rbx = &A[i*n]

    # Dot product: sum(A[i*n+j] * y_1[j]) for j=0..n-1
    mov     %r13, %rdx          # rdx = &y_1[0]
    mov     %r10, %rcx          # rcx = n
    vxorps  %ymm0, %ymm0, %ymm0

.L_p1_dot:
    cmp     $4, %rcx
    jb      .L_p1_dot_tail

    vmovupd (%rbx), %ymm2
    vmovupd (%rdx), %ymm3
    vmulps  %ymm3, %ymm2, %ymm4
    vaddps  %ymm4, %ymm0, %ymm0

    add     $32, %rbx
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .L_p1_dot

.L_p1_dot_tail:
    test    %rcx, %rcx
    je      .L_p1_dot_done

.L_p1_dot_tail_loop:
    movsd   (%rbx), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0, %xmm0
    add     $8, %rbx
    add     $8, %rdx
    dec     %rcx
    jne     .L_p1_dot_tail_loop

.L_p1_dot_done:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $0x2, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # x1[i] += result
    addsd   (%r11), %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    add     $8, %r11

    inc     %rax
    jmp     .L_p1_outer

.L_p1_done:

    # ---- Part 2: x2 += A^T * y_2 ----
    # For each row j of A: x2[i] += A[j*n+i] * y_2[j]
    xor     %rax, %rax         # j = 0

.L_p2_outer:
    cmp     %r10, %rax
    je      .L_p2_done

    # Load and broadcast y_2[j]
    vmovsd  (%r14), %xmm5
    vpbroadcastq %xmm5, %ymm5
    add     $8, %r14

    # row_ptr = A + j * n * 8
    mov     %rax, %rbx
    imul    %r10, %rbx, %rbx
    shl     $3, %rbx
    add     %r15, %rbx          # rbx = &A[j*n]

    mov     %r12, %rdx          # rdx = x2 pointer
    mov     %r10, %rcx          # rcx = n

.L_p2_inner:
    cmp     $4, %rcx
    jb      .L_p2_inner_tail

    vmovupd (%rbx), %ymm2
    vmulps  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddps  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    add     $32, %rbx
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .L_p2_inner

.L_p2_inner_tail:
    test    %rcx, %rcx
    je      .L_p2_inner_done

.L_p2_inner_tail_loop:
    movsd   (%rbx), %xmm2
    mulsd   %xmm5, %xmm2
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)

    add     $8, %rbx
    add     $8, %rdx
    dec     %rcx
    jne     .L_p2_inner_tail_loop

.L_p2_inner_done:
    inc     %rax
    jmp     .L_p2_outer

.L_p2_done:
    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
