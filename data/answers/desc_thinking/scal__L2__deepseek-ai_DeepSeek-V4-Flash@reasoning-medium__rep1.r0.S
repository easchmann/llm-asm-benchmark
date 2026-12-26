    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n (long), xmm0 = a (double), rsi = x (double*)
    # n >= 1

    # If fewer than 4 elements, process all with scalar loop
    cmp $4, %rdi
    jl .Lscalar_all

    # Broadcast scalar 'a' to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    mov %rdi, %rcx
    shr $2, %rcx               # rcx = n / 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1      # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1 # ymm1 = a * x[i..i+3]
    vmovupd %ymm1, (%rsi)      # store back
    add $32, %rsi
    dec %rcx
    jnz .Lvector_loop

    # Process remainder (0 to 3 elements)
    mov %rdi, %rcx
    and $3, %rcx               # rcx = n % 4
    jz .Lreturn                # if remainder is 0, done

    # Scalar loop for the remaining elements
.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1         # xmm1 = a * x[i]
    movsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lscalar_loop

.Lreturn:
    ret

.Lscalar_all:
    # n < 4, process all elements with scalar loop
    mov %rdi, %rcx
    jmp .Lscalar_loop

    .size scal, .-scal
