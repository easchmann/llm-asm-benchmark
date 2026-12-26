.text
.globl scal
.type scal, @function
scal:
    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Compute number of 256-bit vectors (n/4) and remainder (n%4)
    mov rax, rdi        # rax = n
    mov rcx, rax
    shr rcx, 2          # rcx = n / 4
    and rax, 3          # rax = n % 4

    # Vectorized loop: process 4 doubles per iteration
    test rcx, rcx
    jz .Lrem_loop

.Lvec_loop:
    vmovupd ymm1, [rsi]       # load 4 doubles (unaligned)
    vmulpd  ymm1, ymm1, ymm0  # multiply by broadcasted a
    vmovupd [rsi], ymm1       # store back
    add rsi, 32               # advance pointer by 4*8 bytes
    dec rcx
    jnz .Lvec_loop

# Remainder loop: process 0-3 remaining doubles
.Lrem_loop:
    test rax, rax
    jz .Ldone
    vmovsd xmm1, [rsi]        # load one double
    vmulsd xmm1, xmm1, xmm0   # multiply by scalar a (still in xmm0)
    vmovsd [rsi], xmm1        # store back
    add rsi, 8
    dec rax
    jnz .Lrem_loop

.Ldone:
    ret

.size scal, .-scal
