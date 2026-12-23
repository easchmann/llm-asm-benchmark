#include <linux/unistd.h>

.text
.p2align 4,,15
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    testq %rdi, %rdi
    jle .Lreturn

    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    movq %rdi, %rcx       # rcx = n (remaining count)
    xorq %rax, %rax       # rax = index offset (bytes)

.Lvector_loop:
    cmpq $4, %rcx
    jb .Lscalar_loop

    # Load 4 doubles (256 bits) from x
    vmovupd (%rsi,%rax), %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx,%rax), %ymm2
    # ymm1 = a * x
    vmulpd %ymm0, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rdx,%rax)

    addq $32, %rax        # advance by 32 bytes (4 doubles)
    subq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    testq %rcx, %rcx
    je .Lreturn

    # Process remaining 1-3 elements with scalar SSE2 instructions
    movsd (%rsi,%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx,%rax), %xmm1
    movsd %xmm1, (%rdx,%rax)

    addq $8, %rax
    decq %rcx
    jmp .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.size axpy, .-axpy
