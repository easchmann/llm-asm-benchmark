# scal.S
# void scal(long n, double a, double *x)
#   n   -> %rdi
#   a   -> %xmm0
#   x   -> %rsi

    .text
    .globl scal
    .type scal, @function

scal:
    # Save callee-saved registers
    push %rbx
    push %rbp

    # Move scalar a to a safe register (xmm1)
    vmovsd %xmm0, %xmm1

    # Set up pointer and counter
    mov %rsi, %rbp          # rbp = x
    mov %rdi, %rbx          # rbx = n

    # Broadcast scalar a to all lanes of ymm1
    vbroadcastsd %xmm1, %ymm1

    # Check if n >= 4 for vectorized path
    cmp $4, %rbx
    jl .Lscalar_loop

    # Process full groups of 4 doubles
    mov %rbx, %rax          # rax = n
    shr $2, %rax            # rax = n / 4
    jz .Lscalar_loop        # if zero, go scalar

    .align 16
.Lvec_loop:
    vmovupd (%rbp), %ymm2   # load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2   # multiply by a
    vmovupd %ymm2, (%rbp)   # store back
    add $32, %rbp           # advance by 32 bytes
    dec %rax
    jnz .Lvec_loop

    # Handle remainder (n % 4) with scalar loop
    mov %rbx, %rax
    and $3, %rax            # rax = n % 4
    jz .Ldone               # if zero, done

.Lscalar_loop:
    vmovsd (%rbp), %xmm2    # load one double
    vmulsd %xmm1, %xmm2, %xmm2   # multiply by a
    vmovsd %xmm2, (%rbp)    # store back
    add $8, %rbp            # advance by 8 bytes
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    # Restore registers and clear upper YMM state
    pop %rbp
    pop %rbx
    vzeroupper
    ret

    .size scal, .-scal
