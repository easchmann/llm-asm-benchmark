.text
.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    mov %rdi, %rcx            # rcx = n (loop counter)
    vbroadcastsd %xmm0, %ymm0 # ymm0 = {a, a, a, a}

    # Process 4 elements per iteration (AVX)
    cmpq $4, %rcx
    jl .Ltail

.Lloop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi            # advance 4 doubles = 32 bytes
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lloop

.Ltail:
    # Handle remaining 0..3 elements scalar
    testq %rcx, %rcx
    jz .Ldone

.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1        # multiply by scalar a
    movsd %xmm1, (%rsi)
    addq $8, %rsi
    decq %rcx
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
