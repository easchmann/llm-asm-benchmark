.section .rodata
.align 32
.LC0:
    .double 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    // Broadcast 1/3 to all lanes of ymm0
    vbroadcastsd .LC0(%rip), %ymm0

    // Save arguments in caller-saved registers
    mov %rdi, %r8          // tsteps
    mov %rsi, %r9          // n
    mov %rdx, %r10         // A
    mov %rcx, %r11         // B

.outer_loop:
    // ---------- First half-step: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    // Compute vector_count = (n-2)/4, remainder = (n-2)%4
    mov %r9, %rax
    sub $2, %rax           // rax = n-2
    mov %rax, %rcx
    shr $2, %rcx           // rcx = vector_count
    and $3, %rax           // rax = remainder

    // Pointers: input = A, output = B+8 (since first written index is 1)
    mov %r10, %rdi
    lea 8(%r11), %rsi

    // Vectorized loop (4 elements per iteration)
    test %rcx, %rcx
    jz .scalar1
.vector_loop1:
    vmovupd (%rdi), %ymm1          // A[i-1 .. i+2]
    vmovupd 8(%rdi), %ymm2         // A[i   .. i+3]
    vmovupd 16(%rdi), %ymm3        // A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1     // multiply by 1/3
    vmovupd %ymm1, (%rsi)          // store to B[i .. i+3]
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .vector_loop1

.scalar1:
    test %rax, %rax
    jz .first_half_done
.scalar_loop1:
    vmovsd (%rdi), %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vaddsd 16(%rdi), %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .scalar_loop1

.first_half_done:
    // ---------- Second half-step: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    // Recompute vector_count and remainder (same n)
    mov %r9, %rax
    sub $2, %rax
    mov %rax, %rcx
    shr $2, %rcx
    and $3, %rax

    // Pointers: input = B, output = A+8
    mov %r11, %rdi
    lea 8(%r10), %rsi

    test %rcx, %rcx
    jz .scalar2
.vector_loop2:
    vmovupd (%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd 16(%rdi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add $32, %rdi
    add $32, %rsi
    dec %rcx
    jnz .vector_loop2

.scalar2:
    test %rax, %rax
    jz .second_half_done
.scalar_loop2:
    vmovsd (%rdi), %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vaddsd 16(%rdi), %xmm1, %xmm1
    vmulsd .LC0(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .scalar_loop2

.second_half_done:
    // Decrement tsteps and repeat if not zero
    dec %r8
    jnz .outer_loop

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
