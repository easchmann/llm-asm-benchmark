.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # If n < 8, jump to tail handling
    cmp $7, %rdi
    jbe .Ltail

    # Main vector loop: process 8 doubles (64 bytes) per iteration
    .p2align 4
.Lvector_loop:
    # Load 4 doubles from x and y (first half)
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    # Load 4 doubles from x and y (second half)
    vmovupd 32(%rsi), %ymm3
    vmovupd 32(%rdx), %ymm4

    # y = a*x + y (FMA: ymm2 = ymm0*ymm1 + ymm2)
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vfmadd231pd %ymm3, %ymm0, %ymm4

    # Store results back to y
    vmovupd %ymm2, (%rdx)
    vmovupd %ymm4, 32(%rdx)

    # Advance pointers by 64 bytes (8 doubles)
    add $64, %rsi
    add $64, %rdx
    # Decrement counter by 8
    sub $8, %rdi
    # Continue while n >= 8
    cmp $7, %rdi
    ja .Lvector_loop

.Ltail:
    # Handle remaining 0-7 elements
    test %rdi, %rdi
    je .Ldone

    # If 4 or more remaining, process one YMM chunk (4 doubles)
    cmp $3, %rdi
    jbe .Lscalar_loop

    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx)
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi

.Lscalar_loop:
    # Process remaining 0-3 elements with scalar SD instructions
    test %rdi, %rdi
    je .Ldone
    .p2align 2
.Lscalar_loop_body:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    # xmm0 holds 'a' in low 64 bits (from vbroadcastsd)
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jne .Lscalar_loop_body

.Ldone:
    # Clean upper YMM state for SSE compatibility
    vzeroupper
    ret
.size axpy, .-axpy
