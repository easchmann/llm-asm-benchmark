    .section .rodata
    .align 32
.Lc02_ymm:
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11

    mov %rdi, %r12            # r12 = tsteps
    mov %rsi, %r13            # r13 = n
    mov %rdx, %r14            # r14 = A
    mov %rcx, %r15            # r15 = B

    vmovapd .Lc02_ymm(%rip), %ymm0   # ymm0 = 0.2 in all 4 lanes

    # rdx = n * 8 (row stride in bytes)
    mov %r13, %rdx
    shl $3, %rdx

.tsteps_loop:
    # ============ Phase 1: B = 0.2 * stencil(A) ============
    # rbx = &A[i][0], rbp = &A[i-1][0], rax = &A[i+1][0]
    # rdi = &B[i][1]
    lea (%r14, %rdx), %rbx       # rbx = &A[1][0]
    mov %r14, %rbp               # rbp = &A[0][0]
    lea (%r14, %rdx, 2), %rax   # rax = &A[2][0]
    lea 8(%r15, %rdx), %rdi      # rdi = &B[1][1]

    lea -2(%r13), %rsi           # row loop counter = n-2

.phase1_rows:
    # Vector part: (n-2)/4 iterations
    mov %r13, %rcx
    sub $2, %rcx
    shr $2, %rcx

.phase1_vec:
    vmovupd (%rbx), %ymm1        # A[i][j-1 .. j+2]
    vmovupd 8(%rbx), %ymm2       # A[i][j .. j+3]
    vmovupd 16(%rbx), %ymm3      # A[i][j+1 .. j+4]
    vmovupd 8(%rbp), %ymm4       # A[i-1][j .. j+3]
    vmovupd 8(%rax), %ymm5       # A[i+1][j .. j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rbx
    add $32, %rbp
    add $32, %rax
    add $32, %rdi
    dec %rcx
    jnz .phase1_vec

    # Scalar remainder: (n-2)%4 iterations
    mov %r13, %r11
    sub $2, %r11
    and $3, %r11

.phase1_sca:
    test %r11, %r11
    jz .phase1_next_row
    movsd (%rbx), %xmm1          # A[i][j-1]
    movsd 8(%rbx), %xmm2         # A[i][j]
    movsd 16(%rbx), %xmm3        # A[i][j+1]
    movsd 8(%rbp), %xmm4         # A[i-1][j]
    movsd 8(%rax), %xmm5         # A[i+1][j]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    add $8, %rbx
    add $8, %rbp
    add $8, %rax
    add $8, %rdi
    dec %r11
    jnz .phase1_sca

.phase1_next_row:
    add %rdx, %rbx
    add %rdx, %rbp
    add %rdx, %rax
    add %rdx, %rdi
    dec %rsi
    jnz .phase1_rows

    # ============ Phase 2: A = 0.2 * stencil(B) ============
    lea (%r15, %rdx), %rbx       # rbx = &B[1][0]
    mov %r15, %rbp               # rbp = &B[0][0]
    lea (%r15, %rdx, 2), %rax   # rax = &B[2][0]
    lea 8(%r14, %rdx), %rdi      # rdi = &A[1][1]

    lea -2(%r13), %rsi

.phase2_rows:
    mov %r13, %rcx
    sub $2, %rcx
    shr $2, %rcx

.phase2_vec:
    vmovupd (%rbx), %ymm1
    vmovupd 8(%rbx), %ymm2
    vmovupd 16(%rbx), %ymm3
    vmovupd 8(%rbp), %ymm4
    vmovupd 8(%rax), %ymm5
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rbx
    add $32, %rbp
    add $32, %rax
    add $32, %rdi
    dec %rcx
    jnz .phase2_vec

    mov %r13, %r11
    sub $2, %r11
    and $3, %r11

.phase2_sca:
    test %r11, %r11
    jz .phase2_next_row
    movsd (%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    movsd 16(%rbx), %xmm3
    movsd 8(%rbp), %xmm4
    movsd 8(%rax), %xmm5
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
    add $8, %rbx
    add $8, %rbp
    add $8, %rax
    add $8, %rdi
    dec %r11
    jnz .phase2_sca

.phase2_next_row:
    add %rdx, %rbx
    add %rdx, %rbp
    add %rdx, %rax
    add %rdx, %rdi
    dec %rsi
    jnz .phase2_rows

    dec %r12
    jnz .tsteps_loop

    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size jacobi2d, .-jacobi2d
