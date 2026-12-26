    .globl heat3d
    .text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r13          # r13 = tsteps counter
    mov %rsi, %r12          # r12 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B

# ---------------- time loop ----------------
.LT:
    cmpq $0, %r13
    jle .Lend
    decq %r13

# =========== pass 1: dst = B, src = A ===========
    mov %r14, %rbp          # rbp = src
    mov %r15, %rbx          # rbx = dst
    mov $1, %rsi

.LI1:
    lea 1(%rsi), %rax
    cmp %r12, %rax
    jge .LI1e
    mov $1, %rdx

.LJ1:
    lea 1(%rdx), %rax
    cmp %r12, %rax
    jge .LJ1e

    # r8  = &src[i-1][j][0]
    # r9  = &src[i  ][j][0]
    # r10 = &src[i+1][j][0]
    # r11 = &dst[i  ][j][0]
    mov %rsi, %rax
    dec %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r8

    mov %rsi, %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r9
    lea (%rbx, %rax, 8), %r11

    mov %rsi, %rax
    inc %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r10

    mov %r12, %rcx
    shl $3, %rcx            # rcx = 8*n  (byte stride between j rows)

    mov $1, %rax            # k

.LK1:
    lea 1(%rax), %rdi
    cmp %r12, %rdi
    jge .LK1e

    imul $8, %rax, %rdi     # rdi = 8*k

    vmovsd (%r9, %rdi), %xmm0       # A(i,j,k)
    vmovsd (%r8, %rdi), %xmm1       # A(i-1,j,k)
    vmovsd (%r10, %rdi), %xmm2      # A(i+1,j,k)

    sub %rcx, %rdi
    vmovsd (%r9, %rdi), %xmm3       # A(i,j-1,k)
    add %rcx, %rdi
    add %rcx, %rdi
    vmovsd (%r9, %rdi), %xmm4       # A(i,j+1,k)
    sub %rcx, %rdi                  # rdi = 8*k again

    vmovsd -8(%r9, %rdi), %xmm5     # A(i,j,k-1)
    vmovsd 8(%r9, %rdi), %xmm6      # A(i,j,k+1)

    vmovapd %xmm0, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7      # 2*center

    vsubsd %xmm7, %xmm2, %xmm8
    vaddsd %xmm1, %xmm8, %xmm8      # i-dir second difference
    vsubsd %xmm7, %xmm4, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9      # j-dir second difference
    vsubsd %xmm7, %xmm6, %xmm10
    vaddsd %xmm5, %xmm10, %xmm10    # k-dir second difference

    vaddsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm10, %xmm8, %xmm8

    vmulsd .Lc0125(%rip), %xmm8, %xmm8
    vaddsd %xmm0, %xmm8, %xmm8

    vmovsd %xmm8, (%r11, %rdi)      # dst(i,j,k)

    inc %rax
    jmp .LK1

.LK1e:
    inc %rdx
    jmp .LJ1

.LJ1e:
    inc %rsi
    jmp .LI1

.LI1e:

# =========== pass 2: dst = A, src = B ===========
    mov %r15, %rbp          # rbp = src = B
    mov %r14, %rbx          # rbx = dst = A
    mov $1, %rsi

.LI2:
    lea 1(%rsi), %rax
    cmp %r12, %rax
    jge .LI2e
    mov $1, %rdx

.LJ2:
    lea 1(%rdx), %rax
    cmp %r12, %rax
    jge .LJ2e

    mov %rsi, %rax
    dec %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r8

    mov %rsi, %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r9
    lea (%rbx, %rax, 8), %r11

    mov %rsi, %rax
    inc %rax
    imul %r12, %rax
    add %rdx, %rax
    imul %r12, %rax
    lea (%rbp, %rax, 8), %r10

    mov %r12, %rcx
    shl $3, %rcx

    mov $1, %rax

.LK2:
    lea 1(%rax), %rdi
    cmp %r12, %rdi
    jge .LK2e

    imul $8, %rax, %rdi

    vmovsd (%r9, %rdi), %xmm0       # B(i,j,k)
    vmovsd (%r8, %rdi), %xmm1       # B(i-1,j,k)
    vmovsd (%r10, %rdi), %xmm2      # B(i+1,j,k)

    sub %rcx, %rdi
    vmovsd (%r9, %rdi), %xmm3       # B(i,j-1,k)
    add %rcx, %rdi
    add %rcx, %rdi
    vmovsd (%r9, %rdi), %xmm4       # B(i,j+1,k)
    sub %rcx, %rdi

    vmovsd -8(%r9, %rdi), %xmm5     # B(i,j,k-1)
    vmovsd 8(%r9, %rdi), %xmm6      # B(i,j,k+1)

    vmovapd %xmm0, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7      # 2*center

    vsubsd %xmm7, %xmm2, %xmm8
    vaddsd %xmm1, %xmm8, %xmm8
    vsubsd %xmm7, %xmm4, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vsubsd %xmm7, %xmm6, %xmm10
    vaddsd %xmm5, %xmm10, %xmm10

    vaddsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm10, %xmm8, %xmm8

    vmulsd .Lc0125(%rip), %xmm8, %xmm8
    vaddsd %xmm0, %xmm8, %xmm8

    vmovsd %xmm8, (%r11, %rdi)      # dst(i,j,k)

    inc %rax
    jmp .LK2

.LK2e:
    inc %rdx
    jmp .LJ2

.LJ2e:
    inc %rsi
    jmp .LI2

.LI2e:
    jmp .LT

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
