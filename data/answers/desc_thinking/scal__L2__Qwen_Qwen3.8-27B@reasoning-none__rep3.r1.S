    .file   "scal.s"
    .globl  scal
    .type   scal, @function
scal:
    # System V ABI:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)
    #
    # Multiply each element x[i] by a in place.
    #
    # Plan:
    #   - Use AVX to process 4 doubles at a time
    #   - Handle remaining 0-3 doubles with scalar SSE
    #
    # Registers used:
    #   rdi: n (input, clobbered)
    #   rsi: x pointer (input, clobbered)
    #   xmm0: a (input, clobbered)
    #   rdx: running pointer to x
    #   rcx: loop counter
    #   rax: temporary for n
    #   ymm0: broadcast of a (4 copies)
    #   ymm1: temp for AVX multiply result
    #   xmm1: a (for scalar tail)
    #   xmm2: temp for scalar multiply result
    #
    # Callee-saved registers we preserve: none needed since we only use
    # caller-saved registers and stack is clean.

    # Save 'a' from xmm0 to xmm1 for the tail loop
    movsd   xmm1, xmm0

    # Broadcast a to all 4 double lanes in ymm0
    # vpbroadcastsd ymm, xmm/m64
    vpbroadcastsd ymm0, xmm0

    # Set up pointers and counters
    mov     rdx, rsi       # rdx = x
    mov     rax, rdi       # rax = n

    # Main AVX loop: process 4 doubles at a time
    # Count of full groups of 4
    shr     rax, 2         # rax = n / 4

.Lavx_loop:
    test    rax, rax
    jz      .Ltail

    # Load 4 doubles, multiply by a, store back
    vmovapd ymm1, [rdx]
    vmulpd  ymm1, ymm1, ymm0
    vmovapd [rdx], ymm1

    add     rdx, 32        # advance by 4 * 8 bytes
    dec     rax
    jne     .Lavx_loop

    # Tail: process remaining (n % 4) elements
.Ltail:
    # Compute n % 4 using the original n in rdi
    mov     rcx, rdi
    and     rcx, 3

.Ltail_loop:
    test    rcx, rcx
    jz      .Ldone

    # Load scalar double, multiply by a, store back
    movsd   xmm2, [rdx]
    vmulsd  xmm2, xmm2, xmm1
    movsd   [rdx], xmm2

    add     rdx, 8
    dec     rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
