.section .text
.globl trmm
.p2align 4
trmm:
    # SysV: rdi=m, rsi=n, xmm0=alpha, rcx=A, rdx=B
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14          # r14 = m
    mov %rsi, %r15          # r15 = n
    mov %rcx, %r12          # r12 = A base
    mov %rdx, %r13          # r13 = B base

    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha in all 4 lanes

    # r8 = A row byte stride = m*8
    mov %r14, %r8
    shl $3, %r8
    # r9 = B row byte stride = n*8
    mov %r15, %r9
    shl $3, %r9

    xor %r10, %r10          # r10 = i

.Li_loop:
    cmp %r14, %r10
    jge .Li_end

    xor %r11, %r11          # r11 = j

.Lj_vec_loop:
    mov %r11, %rax
    add $4, %rax
    cmp %r15, %rax
    jg .Lj_scalar_start

    # rax = i*n + j
    mov %r10, %rax
    imul %r15, %rax
    add %r11, %rax
    lea (%r13, %rax, 8), %rdi   # rdi = &B[i][j]
    vmovupd (%rdi), %ymm0       # acc = B[i][j..j+3]

    lea 1(%r10), %rbx           # rbx = k = i+1
    cmp %r14, %rbx
    jge .Lvec_finish

    # rsi = &A[k][i]
    mov %rbx, %rsi
    imul %r14, %rsi
    add %r10, %rsi
    lea (%r12, %rsi, 8), %rsi

    # rbp = &B[k][j]
    mov %rbx, %rbp
    imul %r15, %rbp
    add %r11, %rbp
    lea (%r13, %rbp, 8), %rbp

.Lk_vec_loop:
    cmp %r14, %rbx
    jge .Lvec_finish

    vbroadcastsd (%rsi), %ymm1  # A[k][i]
    vmovupd (%rbp), %ymm2       # B[k][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # acc += A*B

    inc %rbx
    add %r8, %rsi               # next row of A (m*8 bytes)
    add %r9, %rbp               # next row of B (n*8 bytes)
    jmp .Lk_vec_loop

.Lvec_finish:
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add $4, %r11
    jmp .Lj_vec_loop

.Lj_scalar_start:
.Lj_scalar_loop:
    cmp %r15, %r11
    jge .Li_next

    mov %r10, %rax
    imul %r15, %rax
    add %r11, %rax
    lea (%r13, %rax, 8), %rdi
    vmovsd (%rdi), %xmm0

    lea 1(%r10), %rbx
    cmp %r14, %rbx
    jge .Lscalar_finish

    mov %rbx, %rsi
    imul %r14, %rsi
    add %r10, %rsi
    lea (%r12, %rsi, 8), %rsi

    mov %rbx, %rbp
    imul %r15, %rbp
    add %r11, %rbp
    lea (%r13, %rbp, 8), %rbp

.Lk_scalar_loop:
    cmp %r14, %rbx
    jge .Lscalar_finish

    vmovsd (%rsi), %xmm1
    vmovsd (%rbp), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc %rbx
    add %r8, %rsi
    add %r9, %rbp
    jmp .Lk_scalar_loop

.Lscalar_finish:
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    inc %r11
    jmp .Lj_scalar_loop

.Li_next:
    inc %r10
    jmp .Li_loop

.Li_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
