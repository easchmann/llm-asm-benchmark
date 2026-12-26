.section .rodata
.align 32
one_third:
    .double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    push %r12
    push %r13

    vbroadcastsd one_third(%rip), %ymm0

    mov %rdi, %r8         # tsteps
    mov %rsi, %r9         # n
    mov %rdx, %r10        # A
    mov %rcx, %r11        # B

    # Compute vector_count and remainder_count once
    mov %r9, %rax
    sub $2, %rax          # n-2
    mov %rax, %r12
    shr $2, %r12          # vector_count
    and $3, %rax
    mov %rax, %r13        # remainder_count

    test %r8, %r8
    je .Ldone

.Louter:
    # Step 1: B from A
    mov %r10, %rsi        # A_base
    mov %r11, %rdi        # B_base
    add $8, %rdi          # B_base + 8 (first interior element)
    mov %r12, %rcx        # vector_count
    test %rcx, %rcx
    je .Lstep1_scalar

.Lstep1_vector:
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rcx
    jne .Lstep1_vector

.Lstep1_scalar:
    mov %r13, %rcx        # remainder_count
    test %rcx, %rcx
    je .Lstep1_done
.Lstep1_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd 8(%rsi), %xmm2
    vmovsd 16(%rsi), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jne .Lstep1_scalar_loop

.Lstep1_done:
    # Step 2: A from B
    mov %r11, %rsi        # B_base
    mov %r10, %rdi        # A_base
    add $8, %rdi          # A_base + 8
    mov %r12, %rcx        # vector_count
    test %rcx, %rcx
    je .Lstep2_scalar

.Lstep2_vector:
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add $32, %rsi
    add $32, %rdi
    dec %rcx
    jne .Lstep2_vector

.Lstep2_scalar:
    mov %r13, %rcx        # remainder_count
    test %rcx, %rcx
    je .Lstep2_done
.Lstep2_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd 8(%rsi), %xmm2
    vmovsd 16(%rsi), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jne .Lstep2_scalar_loop

.Lstep2_done:
    dec %r8
    jne .Louter

.Ldone:
    pop %r13
    pop %r12
    ret
