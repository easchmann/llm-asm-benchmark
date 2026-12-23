    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B

# Constantes en rodata
.section .rodata
    .align 8
.LC0:
    .double 0.2

.text
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # rbx = tsteps
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # r13 = n * 8 (bytes per row)
    leaq    (,%r12,8), %r13

    # Broadcast 0.2 into ymm15 (usado en todo)
    vbroadcastsd .LC0(%rip), %ymm15

    testq   %rbx, %rbx
    jz      .L_done

.L_t_loop:
    # -------- Etapa 1: B = f(A) --------
    # Preparar punteros para fila i = 1
    movq    %r14, %rax          # rax = A (fila actual)
    addq    %r13, %rax          # rax = A + n
    movq    %r14, %rbp          # rbp = A (fila anterior)
    leaq    (%r14,%r13,2), %rcx # rcx = A + 2n (fila siguiente)
    movq    %r15, %rdx          # rdx = B
    addq    %r13, %rdx          # rdx = B + n

    movq    %r12, %r8
    subq    $2, %r8             # r8 = n-2 (número de filas internas)

.L_row_loop_1:
    # ---------- Procesar fila interna ----------
    movq    $1, %r9             # j = 1
    movq    %r12, %r10
    subq    $2, %r10            # r10 = n-2 (último j)

    cmpq    $3, %r10
    jle     .L_scalar_loop_1    # si n-2 <= 3, solo scalar

    # Vector loop: hasta j <= n-5
    movq    %r12, %r11
    subq    $5, %r11            # r11 = n-5

.L_vec_loop_1:
    cmpq    %r11, %r9
    jg      .L_vec_done_1

    # left   = curr + (j-1)
    leaq    -8(%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm1
    # center = curr + j
    leaq    (%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm2
    # right  = curr + (j+1)
    leaq    8(%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm3
    # prev   = prev + j
    leaq    (%rbp,%r9,8), %rsi
    vmovupd (%rsi), %ymm4
    # next   = next + j
    leaq    (%rcx,%r9,8), %rsi
    vmovupd (%rsi), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    leaq    (%rdx,%r9,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %r9
    jmp     .L_vec_loop_1

.L_vec_done_1:
    cmpq    %r10, %r9
    jg      .L_row_done_1

.L_scalar_loop_1:
    # B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    leaq    -8(%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    leaq    (%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm0
    leaq    8(%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbp,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rcx,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    leaq    (%rdx,%r9,8), %rsi
    vmovsd  %xmm0, (%rsi)

    incq    %r9
    cmpq    %r10, %r9
    jle     .L_scalar_loop_1

.L_row_done_1:
    # Avanzar punteros a siguiente fila interna
    addq    %r13, %rax
    addq    %r13, %rbp
    addq    %r13, %rcx
    addq    %r13, %rdx
    decq    %r8
    jnz     .L_row_loop_1

    # -------- Etapa 2: A = f(B) --------
    # Preparar punteros: ahora fuente = B, destino = A
    movq    %r15, %rax          # rax = B (fila actual)
    addq    %r13, %rax          # rax = B + n
    movq    %r15, %rbp          # rbp = B (fila anterior)
    leaq    (%r15,%r13,2), %rcx # rcx = B + 2n (fila siguiente)
    movq    %r14, %rdx          # rdx = A
    addq    %r13, %rdx          # rdx = A + n

    movq    %r12, %r8
    subq    $2, %r8

.L_row_loop_2:
    movq    $1, %r9
    movq    %r12, %r10
    subq    $2, %r10
    cmpq    $3, %r10
    jle     .L_scalar_loop_2

    movq    %r12, %r11
    subq    $5, %r11

.L_vec_loop_2:
    cmpq    %r11, %r9
    jg      .L_vec_done_2

    leaq    -8(%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm1
    leaq    (%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm2
    leaq    8(%rax,%r9,8), %rsi
    vmovupd (%rsi), %ymm3
    leaq    (%rbp,%r9,8), %rsi
    vmovupd (%rsi), %ymm4
    leaq    (%rcx,%r9,8), %rsi
    vmovupd (%rsi), %ymm5

    vaddpd  %ymm1, %ymm2, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    leaq    (%rdx,%r9,8), %rsi
    vmovupd %ymm0, (%rsi)

    addq    $4, %r9
    jmp     .L_vec_loop_2

.L_vec_done_2:
    cmpq    %r10, %r9
    jg      .L_row_done_2

.L_scalar_loop_2:
    # A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
    leaq    -8(%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    leaq    (%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm0
    leaq    8(%rax,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rbp,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    leaq    (%rcx,%r9,8), %rsi
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0, %xmm0
    leaq    (%rdx,%r9,8), %rsi
    vmovsd  %xmm0, (%rsi)

    incq    %r9
    cmpq    %r10, %r9
    jle     .L_scalar_loop_2

.L_row_done_2:
    addq    %r13, %rax
    addq    %r13, %rbp
    addq    %r13, %rcx
    addq    %r13, %rdx
    decq    %r8
    jnz     .L_row_loop_2

    decq    %rbx
    jnz     .L_t_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
