.text
.globl trmm
.type trmm, @function
.size trmm, .-trmm

trmm:
    push %rbx
    push %r9
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15

    // Arguments:
    // rdi = m
    // rsi = n
    // xmm0 = alpha
    // rdx = A
    // rcx = B

    mov %rdi, %r13          // r13 = m
    mov %rsi, %r12          // r12 = n
    mov %rdx, %r14          // r14 = A
    mov %rcx, %r15          // r15 = B

    // Save alpha (scalar and vector forms)
    movsd %xmm0, %xmm4     // xmm4 = alpha
    vbroadcastsd %xmm4, %ymm4  // ymm4 = [alpha, alpha, alpha, alpha]

    // r9 = n & ~3 (number of elements in full 4-wide chunks)
    mov %r12, %r9
    and $-4, %r9

    // i = 0
    xor %rax, %rax

.Louter:
    cmp %r13, %rax
    jge .Ldone

    // rcx = i + 1 (first k value)
    lea 1(%rax), %rcx

    // r10 = &B[i*n] = B + i*n*8
    mov %r12, %rbx
    imul %rax, %rbx         // rbx = n*i
    shl $3, %rbx            // rbx = n*i*8
    lea (%r15, %rbx), %r10

.Lk_loop:
    cmp %r13, %rcx
    jge .Lscale

    // Load A[k*m + i]
    mov %r13, %rdx
    imul %rcx, %rdx         // rdx = m*k
    add %rax, %rdx          // rdx = m*k + i
    movsd (%r14, %rdx, 8), %xmm1

    // Broadcast to ymm1
    vbroadcastsd %xmm1, %ymm1

    // r11 = &B[k*n] = B + k*n*8
    mov %r12, %rdx
    imul %rcx, %rdx         // rdx = n*k
    shl $3, %rdx
    lea (%r15, %rdx), %r11

    // 4-wide column loop: B_row_i[j..j+3] += a * B_row_k[j..j+3]
    xor %rsi, %rsi

.Lj_loop:
    cmp %r9, %rsi
    jge .Lj_rem
    vmovupd (%r10, %rsi, 8), %ymm0
    vmovupd (%r11, %rsi, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rsi, 8)
    add $4, %rsi
    jmp .Lj_loop

.Lj_rem:
    cmp %r12, %rsi
    jge .Lnext_k
    movsd (%r11, %rsi, 8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r10, %rsi, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10, %rsi, 8)
    add $1, %rsi
    cmp %r12, %rsi
    jl .Lj_rem

.Lnext_k:
    add $1, %rcx
    jmp .Lk_loop

.Lscale:
    // Scale B row i by alpha
    xor %rsi, %rsi

.Lscale_loop:
    cmp %r9, %rsi
    jge .Lscale_rem
    vmovupd (%r10, %rsi, 8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rsi, 8)
    add $4, %rsi
    jmp .Lscale_loop

.Lscale_rem:
    cmp %r12, %rsi
    jge .Lnext_i
    movsd (%r10, %rsi, 8), %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm0, (%r10, %rsi, 8)
    add $1, %rsi
    cmp %r12, %rsi
    jl .Lscale_rem

.Lnext_i:
    add $1, %rax
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r9
    pop %rbx
    ret
