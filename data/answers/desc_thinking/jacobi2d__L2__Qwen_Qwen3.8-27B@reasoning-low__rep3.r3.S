    .section .rodata
    .align 32
.LC0_02:
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %r12          # r12 = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B
    mov %rdi, %r15          # r15 = tsteps
    lea -2(%rsi), %rbx      # rbx = n - 2 (number of interior elements per row)

    mov %r12, %r8
    shl $3, %r8             # r8 = n * 8 (bytes per row)

    vmovdqa .LC0_02(%rip), %ymm5   # ymm5 = 0.2 broadcast (4 doubles)

.L2_tstep:
    # ============ Pass 1: A -> B ============
    mov $1, %rdi
.L2_A2B_row:
    mov %rdi, %rax
    imul %r12, %rax         # rax = i * n
    shl $3, %rax            # rax = i * n * 8 (byte offset of row i, col 0)

    lea 8(%r13,%rax), %r9   # r9  = &A[i*n+1]   (center, col 1)
    mov %r9, %rdx
    sub %r8, %rdx           # rdx = &A[(i-1)*n+1] (top, col 1)
    mov %r9, %r10
    add %r8, %r10           # r10 = &A[(i+1)*n+1] (bottom, col 1)
    lea 8(%r14,%rax), %r11  # r11 = &B[i*n+1]   (dest, col 1)

    mov %rbx, %rcx
    shr $2, %rcx            # rcx = vec_count = (n-2)/4
    mov %rbx, %rsi
    and $3, %rsi            # rsi = tail = (n-2)%4

    test %rcx, %rcx
    jz .L2_A2B_tail
.L2_A2B_vec:
    vmovups (%rdx), %ymm0        # top    (4 doubles)
    vmovups (%r9), %ymm1         # center (4 doubles)
    vmovups (%r10), %ymm2        # bottom (4 doubles)
    vmovups -8(%r9), %ymm3      # left   (4 doubles, starts 1 before center)
    vmovups 8(%r9), %ymm4       # right  (4 doubles, starts 1 after center)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovups %ymm0, (%r11)
    add $32, %rdx
    add $32, %r9
    add $32, %r10
    add $32, %r11
    dec %rcx
    jnz .L2_A2B_vec

.L2_A2B_tail:
    test %rsi, %rsi
    jz .L2_A2B_next
.L2_A2B_tail_loop:
    vmovsd (%rdx), %xmm0
    addsd (%r9), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm5, %xmm0
    vmovsd %xmm0, (%r11)
    add $8, %rdx
    add $8, %r9
    add $8, %r10
    add $8, %r11
    dec %rsi
    jnz .L2_A2B_tail_loop

.L2_A2B_next:
    inc %rdi
    cmp %rbx, %rdi
    jbe .L2_A2B_row

    # ============ Pass 2: B -> A ============
    mov $1, %rdi
.L2_B2A_row:
    mov %rdi, %rax
    imul %r12, %rax
    shl $3, %rax

    lea 8(%r14,%rax), %r9   # r9  = &B[i*n+1]   (center, col 1)
    mov %r9, %rdx
    sub %r8, %rdx           # rdx = &B[(i-1)*n+1] (top, col 1)
    mov %r9, %r10
    add %r8, %r10           # r10 = &B[(i+1)*n+1] (bottom, col 1)
    lea 8(%r13,%rax), %r11  # r11 = &A[i*n+1]   (dest, col 1)

    mov %rbx, %rcx
    shr $2, %rcx            # rcx = vec_count = (n-2)/4
    mov %rbx, %rsi
    and $3, %rsi            # rsi = tail = (n-2)%4

    test %rcx, %rcx
    jz .L2_B2A_tail
.L2_B2A_vec:
    vmovups (%rdx), %ymm0
    vmovups (%r9), %ymm1
    vmovups (%r10), %ymm2
    vmovups -8(%r9), %ymm3
    vmovups 8(%r9), %ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovups %ymm0, (%r11)
    add $32, %rdx
    add $32, %r9
    add $32, %r10
    add $32, %r11
    dec %rcx
    jnz .L2_B2A_vec

.L2_B2A_tail:
    test %rsi, %rsi
    jz .L2_B2A_next
.L2_B2A_tail_loop:
    vmovsd (%rdx), %xmm0
    addsd (%r9), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm5, %xmm0
    vmovsd %xmm0, (%r11)
    add $8, %rdx
    add $8, %r9
    add $8, %r10
    add $8, %r11
    dec %rsi
    jnz .L2_B2A_tail_loop

.L2_B2A_next:
    inc %rdi
    cmp %rbx, %rdi
    jbe .L2_B2A_row

    dec %r15
    jnz .L2_tstep

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d
