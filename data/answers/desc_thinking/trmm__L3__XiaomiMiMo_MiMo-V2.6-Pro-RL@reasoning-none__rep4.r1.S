    .text
    .globl trmm
    .type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    test    %rdi, %rdi
    jle     .Lreturn
    test    %rsi, %rsi
    jle     .Lreturn

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    xor     %r12, %r12          # r12 = i = 0

.Li_loop:
    cmp     %rdi, %r12
    jge     .Li_done

    xor     %r13, %r13          # r13 = j = 0

.Lj_loop:
    mov     %rsi, %rax
    sub     %r13, %rax
    cmp     $4, %rax
    jl      .Lscalar_path

    # === Vector path: process 4 columns at a time ===
    # Load B[i, j:j+4]
    # B_addr = B + (i*n + j)*8
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    lea     (%r8, %rax, 8), %rax
    vmovupd (%rax), %ymm1

    # k loop: k = i+1 .. m-1
    lea     1(%r12), %r14       # r14 = k = i+1

.Lk_vec:
    cmp     %rdi, %r14
    jge     .Lk_vec_done

    # Load A[k, i] into ymm2 broadcast
    # A_addr = A + (k*m + i)*8
    mov     %r14, %rbx
    imul    %rdi, %rbx
    add     %r12, %rbx
    vbroadcastsd (%rcx, %rbx, 8), %ymm2

    # Load B[k, j:j+4]
    # B_addr = B + (k*n + j)*8
    mov     %r14, %rbx
    imul    %rsi, %rbx
    add     %r13, %rbx
    lea     (%r8, %rbx, 8), %rbx

    vmovupd (%rbx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    inc     %r14
    jmp     .Lk_vec

.Lk_vec_done:
    # Multiply by alpha and store back
    vmulpd  %ymm0, %ymm1, %ymm1
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    lea     (%r8, %rax, 8), %rax
    vmovupd %ymm1, (%rax)

    add     $4, %r13
    jmp     .Lj_loop

.Lscalar_path:
    # === Scalar path for remaining columns ===
    cmp     %rsi, %r13
    jge     .Li_next

    # Load B[i, j]
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovsd  (%r8, %rax, 8), %xmm1

    # k loop: k = i+1 .. m-1
    lea     1(%r12), %r14       # r14 = k = i+1

.Lk_scalar:
    cmp     %rdi, %r14
    jge     .Lk_scalar_done

    # Load A[k, i]
    mov     %r14, %rbx
    imul    %rdi, %rbx
    add     %r12, %rbx
    vmovsd  (%rcx, %rbx, 8), %xmm2

    # Load B[k, j]
    mov     %r14, %rbx
    imul    %rsi, %rbx
    add     %r13, %rbx
    vmovsd  (%r8, %rbx, 8), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    inc     %r14
    jmp     .Lk_scalar

.Lk_scalar_done:
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store back
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovsd  %xmm1, (%r8, %rax, 8)

    inc     %r13
    jmp     .Lscalar_path

.Li_next:
    inc     %r12
    jmp     .Li_loop

.Li_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx

.Lreturn:
    ret

    .section .note.GNU-stack,"",@progbits
