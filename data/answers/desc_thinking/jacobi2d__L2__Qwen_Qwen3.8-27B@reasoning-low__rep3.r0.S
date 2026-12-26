    .section .rodata
    .align 32
.LC0_02:
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
    .quad 0x3FC999999999999A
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
    lea -2(%rsi), %rbx      # rbx = n - 2 (interior dimension)

    # ymm5 = 0.2 broadcast to all 8 lanes
    vmovdqa .LC0_02(%rip), %ymm5

.L2_tstep:
    # ============ Pass 1: A -> B ============
    mov $1, %rdi            # row index i = 1
.L2_A2B_row:
    imul %r12, %rdi, %r8    # r8 = i * n
    lea (%r13,%r8), %r9     # r9  = A + i*n  (src row)
    lea (%r14,%r8), %rax    # rax = B + i*n  (dst row)

    # vec_count = (n-2)/8, tail = (n-2)%8
    mov %rbx, %rcx
    mov %rcx, %r10
    shr $3, %rcx            # rcx = vec_count
    and $7, %r10            # r10 = tail

    lea 1(%r9), %rdx        # rdx = src center pointer (col 1)
    lea 1(%rax), %r11       # r11 = dst pointer (col 1)

    test %rcx, %rcx
    jz .L2_A2B_tail
.L2_A2B_vec:
    vmovups -%r12(%rdx), %ymm0   # top:    A[(i-1)*n + j]
    vmovups (%rdx), %ymm1        # center: A[i*n + j]
    vmovups %r12(%rdx), %ymm2    # bottom: A[(i+1)*n + j]
    vmovups -1(%rdx), %ymm3      # left:   A[i*n + j-1]
    vmovups 1(%rdx), %ymm4       # right:  A[i*n + j+1]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovups %ymm0, (%r11)
    add $64, %rdx
    add $64, %r11
    dec %rcx
    jnz .L2_A2B_vec

.L2_A2B_tail:
    test %r10, %r10
    jz .L2_A2B_next
.L2_A2B_tail_loop:
    vmovsd -%r12(%rdx), %xmm0
    vaddsd (%rdx), %xmm0
    vaddsd %r12(%rdx), %xmm0
    vaddsd -1(%rdx), %xmm0
    vaddsd 1(%rdx), %xmm0
    vmulsd %xmm5, %xmm0
    vmovsd %xmm0, (%r11)
    add $8, %rdx
    add $8, %r11
    dec %r10
    jnz .L2_A2B_tail_loop

.L2_A2B_next:
    inc %rdi
    cmp %rbx, %rdi
    jbe .L2_A2B_row

    # ============ Pass 2: B -> A ============
    mov $1, %rdi
.L2_B2A_row:
    imul %r12, %rdi, %r8
    lea (%r14,%r8), %r9     # r9  = B + i*n  (src row)
    lea (%r13,%r8), %rax    # rax = A + i*n  (dst row)

    mov %rbx, %rcx
    mov %rcx, %r10
    shr $3, %rcx
    and $7, %r10

    lea 1(%r9), %rdx
    lea 1(%rax), %r11

    test %rcx, %rcx
    jz .L2_B2A_tail
.L2_B2A_vec:
    vmovups -%r12(%rdx), %ymm0
    vmovups (%rdx), %ymm1
    vmovups %r12(%rdx), %ymm2
    vmovups -1(%rdx), %ymm3
    vmovups 1(%rdx), %ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovups %ymm0, (%r11)
    add $64, %rdx
    add $64, %r11
    dec %rcx
    jnz .L2_B2A_vec

.L2_B2A_tail:
    test %r10, %r10
    jz .L2_B2A_next
.L2_B2A_tail_loop:
    vmovsd -%r12(%rdx), %xmm0
    vaddsd (%rdx), %xmm0
    vaddsd %r12(%rdx), %xmm0
    vaddsd -1(%rdx), %xmm0
    vaddsd 1(%rdx), %xmm0
    vmulsd %xmm5, %xmm0
    vmovsd %xmm0, (%r11)
    add $8, %rdx
    add $8, %r11
    dec %r10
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
