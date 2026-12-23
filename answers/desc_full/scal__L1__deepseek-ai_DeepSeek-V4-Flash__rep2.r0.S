# scal.S
# void scal(long n, double a, double *x)
#   n   -> %rdi
#   a   -> %xmm0
#   x   -> %rsi

    .text
    .globl scal
    .type scal, @function

scal:
    # Save callee-saved registers we will use
    push %rbx
    push %rbp

    # We'll use rbx for loop counter, rbp for pointer
    mov %rdi, %rbx          # rbx = n
    mov %rsi, %rbp          # rbp = x

    # Broadcast scalar 'a' to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Check if n >= 4 (so we can do vectorized path)
    cmp $4, %rbx
    jl .Lscalar_loop

    # Main vectorized loop: process 4 doubles per iteration
    mov %rbx, %rax          # rax = n
    shr $2, %rax            # rax = n / 4 (number of full groups)
    jz .Lscalar_loop        # if no groups, skip

    .align 16
.Lvec_loop:
    vmovupd (%rbp), %ymm0   # load 4 doubles
    vmulpd %ymm1, %ymm0, %ymm0   # multiply by a
    vmovupd %ymm0, (%rbp)   # store back
    add $32, %rbp           # advance pointer by 32 bytes (4 doubles)
    dec %rax
    jnz .Lvec_loop

    # Now handle remainder (n % 4)
    mov %rbx, %rax
    and $3, %rax            # rax = n % 4
    jz .Ldone               # if zero, we're done

.Lscalar_loop:
    # process one double at a time
    vmovsd (%rbp), %xmm2    # load one double
    vmulsd %xmm0, %xmm2, %xmm2   # multiply by a
    vmovsd %xmm2, (%rbp)    # store back
    add $8, %rbp            # advance pointer by 8 bytes
    dec %rbx
    jnz .Lscalar_loop

.Ldone:
    pop %rbp
    pop %rbx
    vzeroupper              # clear upper YMM state (good practice)
    ret

    .size scal, .-scal
