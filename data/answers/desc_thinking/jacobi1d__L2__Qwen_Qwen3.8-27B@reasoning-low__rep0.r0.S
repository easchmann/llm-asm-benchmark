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
    # ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    mov %r11, %rcx
    shr $2, %rcx          # number of AVX iterations

    lea (%r14), %rsi      # &A[0]  (v0 base)
    lea 16(%r14), %rdx   # &A[2]  (v1 base)
    lea 8(%r15), %rbx    # &B[1]  (store base)

    test %rcx, %rcx
    je .scalar1
.vec1:
    vmovupd (%rsi), %ymm0             # [A[4k], A[4k+1], A[4k+2], A[4k+3]]
    vmovupd (%rdx), %ymm1             # [A[4k+2], A[4k+3], A[4k+4], A[4k+5]]
    vpermilpd $0x49, %ymm0, %ymm1, %ymm2  # [A[4k+1], A[4k+2], A[4k+3], A[4k+4]]
    vaddpd %ymm0, %ymm2, %ymm3       # left + mid
    vaddpd %ymm1, %ymm3, %ymm3       # + right
    vmulpd %ymm6, %ymm3, %ymm3       # * (1/3)
    vmovupd %ymm3, (%rbx)
    add $32, %rsi
    add $32, %rdx
    add $32, %rbx
    dec %rcx
    jnz .vec1

.scalar1:
    mov %r11, %rax
    and $3, %rax            # remainder count (0..3)
    test %rax, %rax
    je .pass2
    mov %r11, %rdx
    sub %rax, %rdx          # rdx = 4*((n-2)/4)
    lea (%r14, %rdx, 8), %rsi      # &A[rdx] = &A[start-1]
    lea 8(%r15, %rdx, 8), %rdx    # &B[rdx+1] = &B[start]
.scal1:
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    vmulpd %xmm6, %xmm0, %xmm0
    movsd %xmm0, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .scal1

    # ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
.pass2:
    mov %r11, %rcx
    shr $2, %rcx

    lea (%r15), %rsi       # &B[0]  (v0 base)
    lea 16(%r15), %rdx    # &B[2]  (v1 base)
    lea 8(%r14), %rbx     # &A[1]  (store base)

    test %rcx, %rcx
    je .scalar2
.vec2:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vpermilpd $0x49, %ymm0, %ymm1, %ymm2
    vaddpd %ymm0, %ymm2, %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)
    add $32, %rsi
    add $32, %rdx
    add $32, %rbx
    dec %rcx
    jnz .vec2

.scalar2:
    mov %r11, %rax
    and $3, %rax
    test %rax, %rax
    je .next_step
    mov %r11, %rdx
    sub %rax, %rdx
    lea (%r15, %rdx, 8), %rsi      # &B[rdx] = &B[start-1]
    lea 8(%r14, %rdx, 8), %rdx    # &A[rdx+1] = &A[start]
.scal2:
    movsd (%rsi), %xmm0
    addsd 8(%rsi), %xmm0
    addsd 16(%rsi), %xmm0
    vmulpd %xmm6, %xmm0, %xmm0
    movsd %xmm0, (%rdx)
    add $8, %rsi
    add $8, %rdx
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
