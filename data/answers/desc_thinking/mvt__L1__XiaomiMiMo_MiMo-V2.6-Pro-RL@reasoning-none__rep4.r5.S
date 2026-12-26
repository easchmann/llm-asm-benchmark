    .text
    .globl mvt
    .type mvt, @function

/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 * rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * Part 1: x1[i] += sum_j A[i][j] * y_1[j]
 * Part 2: x2[i] += sum_j A[j][i] * y_2[j]
 */

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = n
    mov     %r8,  %r15          # r15 = y_2 (save; %r8 is clobbered in Part 1)

    vzeroupper

    # ===== Part 1: x1[i] += sum_j A[i][j] * y_1[j] =====
    xor     %rbx, %rbx          # rbx = row index i

.p1_row_loop:
    cmp     %r12, %rbx
    jge     .p1_done

    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r9, %rax, 8), %r13   # r13 = &A[i][0]

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %xmm10, %xmm10, %xmm10

    mov     %rcx, %r14           # r14 = &y_1[0]
    mov     %r12, %rax           # rax = column count

.p1_vec8:
    cmp     $8, %rax
    jl      .p1_vec4

    vmovupd (%r13),   %ymm4
    vmovupd 32(%r13), %ymm5
    vmovupd (%r14),   %ymm6
    vmovupd 32(%r14), %ymm7
    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1

    add     $64, %r13
    add     $64, %r14
    sub     $8, %rax
    jmp     .p1_vec8

.p1_vec4:
    cmp     $4, %rax
    jl      .p1_scalar_done

    vmovupd (%r13), %ymm4
    vmovupd (%r14), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm1

    add     $32, %r13
    add     $32, %r14
    sub     $4, %rax

.p1_scalar_done:
    test    %rax, %rax
    jz      .p1_reduce

.p1_scalar_loop:
    vmovsd  (%r13), %xmm8
    vmovsd  (%r14), %xmm9
    vfmadd231sd %xmm9, %xmm8, %xmm10

    add     $8, %r13
    add     $8, %r14
    dec     %rax
    jnz     .p1_scalar_loop

.p1_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm10, %xmm10

    vmovsd  (%rsi, %rbx, 8), %xmm1
    vaddsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi, %rbx, 8)

    inc     %rbx
    jmp     .p1_row_loop

.p1_done:

    # ===== Part 2: x2[i] += sum_j A[j][i] * y_2[j] =====
    xor     %rbx, %rbx          # rbx = block-start / column index

.p2_vec_block_loop:
    mov     %r12, %rax
    sub     %rbx, %rax
    cmp     $4, %rax
    jl      .p2_scalar_loop

    vpxor   %ymm0, %ymm0, %ymm0

    mov     %rbx, %r13
    shl     $3, %r13
    lea     (%r9, %r13), %r14   # r14 = &A[0][block_start]

    mov     %r15, %r13          # r13 = &y_2[0]
    mov     %r12, %rax          # rax = row count

.p2_vec_row_loop:
    test    %rax, %rax
    jz      .p2_vec_row_done

    vmovupd      (%r14), %ymm1          # A[j][block..block+3]
    vbroadcastsd (%r13), %ymm2          # y_2[j]
    vfmadd231pd  %ymm2, %ymm1, %ymm0

    lea     (%r14, %r12, 8), %r14      # advance to next row of A
    add     $8, %r13
    dec     %rax
    jmp     .p2_vec_row_loop

.p2_vec_row_done:
    sub     $32, %rsp
    vmovupd %ymm0, (%rsp)

    vmovsd  (%rdx, %rbx, 8), %xmm3
    vaddsd  (%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx, %rbx, 8)

    vmovsd  8(%rdx, %rbx, 8), %xmm3
    vaddsd  8(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 8(%rdx, %rbx, 8)

    vmovsd  16(%rdx, %rbx, 8), %xmm3
    vaddsd  16(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 16(%rdx, %rbx, 8)

    vmovsd  24(%rdx, %rbx, 8), %xmm3
    vaddsd  24(%rsp), %xmm3, %xmm3
    vmovsd  %xmm3, 24(%rdx, %rbx, 8)

    add     $32, %rsp

    add     $4, %rbx
    jmp     .p2_vec_block_loop

.p2_scalar_loop:
    cmp     %r12, %rbx
    jge     .p2_done

    vpxor   %xmm0, %xmm0, %xmm0

    mov     %rbx, %r14
    shl     $3, %r14
    add     %r9, %r14           # r14 = &A[0][col]

    mov     %r15, %r13          # r13 = &y_2[0]
    mov     %r12, %rax

.p2_scalar_row_loop:
    test    %rax, %rax
    jz      .p2_scalar_row_done

    vmovsd  (%r14), %xmm1
    vmovsd  (%r13), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    lea     (%r14, %r12, 8), %r14
    add     $8, %r13
    dec     %rax
    jmp     .p2_scalar_row_loop

.p2_scalar_row_done:
    vmovsd  (%rdx, %rbx, 8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx, %rbx, 8)

    inc     %rbx
    jmp     .p2_scalar_loop

.p2_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
