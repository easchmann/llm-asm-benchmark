# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# C = alpha * A*B + beta * C

    .text
    .globl gemm
    .type gemm,@function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %rbx
    mov     %r8,  %rbp
    mov     %r9,  %r15

    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9
    vmovapd      %xmm0, %xmm10
    vmovapd      %xmm1, %xmm11

    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %r10

    mov     %r14, %rax
    shl     $3, %rax
    mov     %rax, %r11

    xor     %rcx, %rcx

.i_loop:
    cmp     %r12, %rcx
    jge     .done

    mov     %rcx, %rax
    imul    %r10, %rax
    lea     (%rbx, %rax), %r8

    mov     %rcx, %rax
    imul    %r11, %rax
    lea     (%rbp, %rax), %r9

    mov     $0, %rdx
    mov     %r13, %rsi

.scale_vec_loop:
    mov     %rsi, %rax
    sub     %rdx, %rax
    cmp     $4, %rax
    jl      .scale_tail
    vmovupd (%r8, %rdx, 8), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rdx, 8)
    add     $4, %rdx
    jmp     .scale_vec_loop

.scale_tail:
    cmp     %rsi, %rdx
    jge     .scale_done
    vmovsd  (%r8, %rdx, 8), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rdx, 8)
    inc     %rdx
    jmp     .scale_tail

.scale_done:
    xor     %rdx, %rdx

.k_loop:
    cmp     %r14, %rdx
    jge     .i_next

    vmovsd  (%r9, %rdx, 8), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    mov     %rdx, %rax
    imul    %r10, %rax
    lea     (%r15, %rax), %rdi

    xor     %rsi, %rsi

.j_vec_loop:
    mov     %r13, %rax
    sub     %rsi, %rax
    cmp     $4, %rax
    jl      .j_tail

    vmovupd (%rdi, %rsi, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r8, %rsi, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rsi, 8)

    add     $4, %rsi
    jmp     .j_vec_loop

.j_tail:
    cmp     %r13, %rsi
    jge     .j_done

    vmovsd  (%rdi, %rsi, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r8, %rsi, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8, %rsi, 8)

    inc     %rsi
    jmp     .j_tail

.j_done:
    inc     %rdx
    jmp     .k_loop

.i_next:
    inc     %rcx
    jmp     .i_loop

.done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
