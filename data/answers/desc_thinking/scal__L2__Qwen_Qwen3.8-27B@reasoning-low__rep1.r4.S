.code64
.text
.globl scal
.type scal, @function
scal:
    # System V ABI: n in rdi, a in xmm0, x in rsi

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Save scalar a for tail handling
    movsd      %xmm0, %xmm1

    # Compute main loop count (n/4) and tail count (n%4)
    mov        %rdi, %rax
    and        $-4, %rdi        # rdi = n & ~3
    sub        %rdi, %rax       # rax = n % 4
    shr        $2, %rdi         # rdi = n / 4

    # --- Main loop: 4 doubles per iteration ---
.Lmain:
    vmovupd    (%rsi), %ymm2
    vmulpd     %ymm0, %ymm2, %ymm2
    vmovupd    %ymm2, (%rsi)
    add        $32, %rsi
    dec        %rdi
    jnz        .Lmain

    # --- Tail: at most 3 remaining elements ---
    test       %rax, %rax
    je         .Ldone
.Ltail:
    vmovsd     (%rsi), %xmm2
    vmulsd     %xmm1, %xmm2, %xmm2
    vmovsd     %xmm2, (%rsi)
    add        $8, %rsi
    dec        %rax
    jnz        .Ltail

.Ldone:
    ret
.size scal, .-scal
