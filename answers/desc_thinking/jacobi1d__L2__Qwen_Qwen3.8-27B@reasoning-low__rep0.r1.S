    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.LC_one_third:
    .quad 0x3FD5555555555555   # 1.0/3.0 as IEEE 754 double

    .text
jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    lea -2(%r13), %r11    # r11 = n - 2 (number of interior points)
    vbroadcastsd .LC_one_third(%rip), %ymm6

.step_loop:
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ----
    mov %r11, %rcx
    shr $2, %rcx          # number of AVX iterations (groups of 4)

    lea (%r14), %rsi           # A[0]   -> v_left base
    lea 8(%r14), %rdx         # A[1]   -> v_mid base
    lea 16(%r14), %r8         # A[2]   -> v_right base
    lea 8(%r15), %r9          # B[1]   -> store base

    test %rcx, %rcx
    je .scalar1
.vec1:
    vmovupd (%rsi), %ymm0     # [A[b-1], A[b], A[b+1], A[b+2]]
    vmovupd (%rdx), %ymm1     # [A[b],   A[b+1], A[b+2], A[b+3]]
    vmovupd (%r8), %ymm2      # [A[b+1], A[b+2], A[b+3], A[b+4]]
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add $32, %rsi
    add $32, %rdx
    add $32, %r8
    add $32, %r9
    dec %rcx
    jnz .vec1

.scalar1:
    mov %r11, %rax
    and $3, %rax
    test %rax, %rax
    je .pass2
    mov %r11, %rdx
    sub %rax, %rdx
    lea (%r14, %rdx, 8), %rsi     # &A[rdx] = &A[base-1]
    lea 8(%r15, %rdx, 8), %r10    # &B[rdx+1] = &B[base]
.scal1:
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    vmulpd %xmm6, %xmm0, %xmm0
    movsd %xmm0, (%r10)
    add $8, %rsi
    add $8, %r10
    dec %rax
    jnz .scal1

    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2 ----
.pass2:
    mov %r11, %rcx
    shr $2, %rcx

    lea (%r15), %rsi           # B[0]   -> v_left base
    lea 8(%r15), %rdx         # B[1]   -> v_mid base
    lea 16(%r15), %r8         # B[2]   -> v_right base
    lea 8(%r14), %r9          # A[1]   -> store base

    test %rcx, %rcx
    je .scalar2
.vec2:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm2
    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%r9)
    add $32, %rsi
    add $32, %rdx
    add $32, %r8
    add $32, %r9
    dec %rcx
    jnz .vec2

.scalar2:
    mov %r11, %rax
    and $3, %rax
    test %rax, %rax
    je .next_step
    mov %r11, %rdx
    sub %rax, %rdx
    lea (%r15, %rdx, 8), %rsi     # &B[rdx] = &B[base-1]
    lea 8(%r14, %rdx, 8), %r10    # &A[rdx+1] = &A[base]
.scal2:
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    vmulpd %xmm6, %xmm0, %xmm0
    movsd %xmm0, (%r10)
    add $8, %rsi
    add $8, %r10
    dec %rax
    jnz .scal2

.next_step:
    dec %r12
    jnz .step_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size jacobi1d, .-jacobi1d
