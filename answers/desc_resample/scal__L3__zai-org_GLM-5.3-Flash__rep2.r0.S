# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x (System V AMD64)
# Multiplies each of the n doubles at x by a, in place.
# Assemble with: as -o scal.o scal.S && ld -o scal scal.o   (or as part of a larger file)

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Reserve a small stack slot to hold 'a' so we can use a
    # memory broadcast (pure AVX1, no AVX2 register-broadcast needed).
    sub     $16, %rsp
    vmovsd  %xmm0, (%rsp)               # store a
    vbroadcastsd (%rsp), %ymm1          # ymm1 = { a, a, a, a }

    # ---------------------------------------------------------------------------
    # Head loop: handle elements one at a time until x is 32-byte aligned.
    # This guarantees the vector loop below can use aligned (vmovapd) accesses.
    # ---------------------------------------------------------------------------
.Lhead:
    test    %rdi, %rdi
    jz      .Ldone
    test    $31, %rsi                   # x % 32 == 0 ?
    jz      .Lmain
    vmovsd  (%rsi), %xmm0               # xmm0 = *x
    vmulsd  %xmm1, %xmm0, %xmm0         # xmm0 *= a
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jmp     .Lhead

    # ---------------------------------------------------------------------------
    # Main loop: 4 doubles (32 bytes) per iteration using 256-bit AVX.
    # x is 32-byte aligned here and stays aligned (advance by 32 each step).
    # ---------------------------------------------------------------------------
.Lmain:
    cmp     $4, %rdi
    jb      .Ltail
    vmovapd (%rsi), %ymm0               # load 4 doubles (aligned)
    vmulpd  %ymm1, %ymm0, %ymm0         # multiply by a
    vmovapd %ymm0, (%rsi)               # store back
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lmain

    # ---------------------------------------------------------------------------
    # Tail loop: up to 3 remaining elements, scalar SSE.
    # ---------------------------------------------------------------------------
.Ltail:
    test    %rdi, %rdi
    jz      .Ldone
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jmp     .Ltail

.Ldone:
    add     $16, %rsp
    ret

    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
