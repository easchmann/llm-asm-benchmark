.section .rodata
.align 32
.LC_one_third:
    .double 0.333333333333333333333333333333333333

.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    // Load 1/3 into ymm3 (broadcast to all 4 lanes)
    vbroadcastsd .LC_one_third(%rip), %ymm3

    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    test %rdi, %rdi
    jle .Lend

.Louter:
    // ---------------------------------------------------------
    // Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2
    // ---------------------------------------------------------
    mov %rsi, %r8           // r8 = n
    sub $2, %r8             // r8 = n-2 (interior count)
    mov %r8, %r9
    shr $2, %r9             // r9 = (n-2)/4  (vector iterations)
    mov %r8, %r10
    and $3, %r10            // r10 = (n-2)%4 (remainder)
    xor %r11, %r11          // r11 = byte offset from interior start (i=1 -> offset 0)

    test %r9, %r9
    jz .Lphase1_tail

.Lphase1_vec:
    // Load three overlapping vectors from A
    // A[i-1 .. i+2] at rdx + r11
    // A[i   .. i+3] at rdx + r11 + 8
    // A[i+1 .. i+4] at rdx + r11 + 16
    vmovupd (%rdx, %r11), %ymm0
    vmovupd 8(%rdx, %r11), %ymm1
    vmovupd 16(%rdx, %r11), %ymm2

    vaddpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4

    // Store to B[i .. i+3] at rcx + 8 + r11
    vmovupd %ymm4, 8(%rcx, %r11)

    add $32, %r11
    dec %r9
    jnz .Lphase1_vec

.Lphase1_tail:
    test %r10, %r10
    jz .Lphase1_done

    mov %r10, %r9           // remainder counter
    xor %r10, %r10          // j = 0
.Lphase1_scalar:
    lea (%rdx, %r11, 1), %rax       // base = A + r11
    vmovsd (%rax, %r10, 8), %xmm0   // A[i-1]
    vmovsd 8(%rax, %r10, 8), %xmm1  // A[i]
    vmovsd 16(%rax, %r10, 8), %xmm2 // A[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0      // multiply by 1/3 (low lane of ymm3)

    lea 8(%rcx, %r11, 1), %rax      // base = B + 8 + r11
    vmovsd %xmm0, (%rax, %r10, 8)   // store B[i]

    inc %r10
    dec %r9
    jnz .Lphase1_scalar

.Lphase1_done:
    // ---------------------------------------------------------
    // Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2
    // ---------------------------------------------------------
    mov %rsi, %r8
    sub $2, %r8
    mov %r8, %r9
    shr $2, %r9
    mov %r8, %r10
    and $3, %r10
    xor %r11, %r11

    test %r9, %r9
    jz .Lphase2_tail

.Lphase2_vec:
    vmovupd (%rcx, %r11), %ymm0
    vmovupd 8(%rcx, %r11), %ymm1
    vmovupd 16(%rcx, %r11), %ymm2

    vaddpd %ymm1, %ymm0, %ymm4
    vaddpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm4, %ymm4

    vmovupd %ymm4, 8(%rdx, %r11)

    add $32, %r11
    dec %r9
    jnz .Lphase2_vec

.Lphase2_tail:
    test %r10, %r10
    jz .Lphase2_done

    mov %r10, %r9
    xor %r10, %r10
.Lphase2_scalar:
    lea (%rcx, %r11, 1), %rax
    vmovsd (%rax, %r10, 8), %xmm0
    vmovsd 8(%rax, %r10, 8), %xmm1
    vmovsd 16(%rax, %r10, 8), %xmm2

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm3, %xmm0, %xmm0

    lea 8(%rdx, %r11, 1), %rax
    vmovsd %xmm0, (%rax, %r10, 8)

    inc %r10
    dec %r9
    jnz .Lphase2_scalar

.Lphase2_done:
    dec %rdi
    jnz .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d
