    .section .rodata
    .align 8
.LC0:
    .quad 0x3FD5555555555555  # 1.0/3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B

    mov %r13, %rbx
    sub $2, %rbx           # rbx = count = n - 2

    outer_loop:
        # --- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---
        lea 8(%r14), %rsi   # rsi = &A[1] (source center)
        lea 8(%r15), %rdi   # rdi = &B[1] (destination)

        mov %rbx, %r11
        mov %r11, %r10
        andq $-4, %r10      # r10 = count & ~3 (vector iterations, 4 per)
        sub %r10, %r11      # r11 = count & 3  (scalar remainder)

        vloop1:
            vmovupd -8(%rsi), %ymm0
            vmovupd (%rsi),   %ymm1
            vmovupd 8(%rsi),  %ymm2
            vaddpd  %ymm1, %ymm0, %ymm0
            vaddpd  %ymm2, %ymm0, %ymm0
            vmulpd  .LC0, %ymm0, %ymm0
            vmovupd %ymm0, (%rdi)
            addq $32, %rsi
            addq $32, %rdi
            subq $4, %r10
            jnz  vloop1

        sloop1:
            movsd -8(%rsi), %xmm0
            movsd (%rsi),   %xmm1
            movsd 8(%rsi),  %xmm2
            addsd %xmm1, %xmm0
            addsd %xmm2, %xmm0
            mulsd .LC0, %xmm0
            movsd %xmm0, (%rdi)
            addq $8, %rsi
            addq $8, %rdi
            decq %r11
            jnz  sloop1

        # --- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---
        lea 8(%r15), %rsi   # rsi = &B[1] (source center)
        lea 8(%r14), %rdi   # rdi = &A[1] (destination)

        mov %rbx, %r11
        mov %r11, %r10
        andq $-4, %r10
        sub %r10, %r11

        vloop2:
            vmovupd -8(%rsi), %ymm0
            vmovupd (%rsi),   %ymm1
            vmovupd 8(%rsi),  %ymm2
            vaddpd  %ymm1, %ymm0, %ymm0
            vaddpd  %ymm2, %ymm0, %ymm0
            vmulpd  .LC0, %ymm0, %ymm0
            vmovupd %ymm0, (%rdi)
            addq $32, %rsi
            addq $32, %rdi
            subq $4, %r10
            jnz  vloop2

        sloop2:
            movsd -8(%rsi), %xmm0
            movsd (%rsi),   %xmm1
            movsd 8(%rsi),  %xmm2
            addsd %xmm1, %xmm0
            addsd %xmm2, %xmm0
            mulsd .LC0, %xmm0
            movsd %xmm0, (%rdi)
            addq $8, %rsi
            addq $8, %rdi
            decq %r11
            jnz  sloop2

        decq %r12
        jnz  outer_loop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size jacobi1d, .-jacobi1d
