.text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar a (in %xmm0) to all 4 lanes of %ymm2
    vbroadcastsd %xmm0, %ymm2

    # Process blocks of 4 doubles while possible
    cmp $4, %rdi
    jl .Ltail

.Lloop4:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1

    # y = a * x + y
    vmulpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    # Advance pointers by 32 bytes (4 doubles) and decrement n by 4
    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lloop4

.Ltail:
    # Handle remaining 0–3 elements with scalar operations
    test %rdi, %rdi
    jz .Ldone

.Lloop1:
    movsd (%rsi), %xmm1      # load x[i]
    mulsd %xmm2, %xmm1       # xmm1 = a * x[i]  (low 64 bits of %xmm2 contain a)
    addsd (%rdx), %xmm1      # xmm1 = a*x[i] + y[i]
    movsd %xmm1, (%rdx)      # store back to y[i]

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop1

.Ldone:
    vzeroupper               # clear upper part of YMM registers for better performance
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
